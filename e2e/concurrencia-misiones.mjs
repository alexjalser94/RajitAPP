// Concurrencia real de misiones (0095) contra el stack LOCAL de Supabase (Docker). Sin dependencias.
// Mismo patrón que concurrencia-retos.mjs: cada llamada es una conexión psql distinta, soltadas a la vez con un
// advisory lock. Invariantes: una sola asignación por jugador y partido, todas las llamadas ven la misma misión,
// sin deadlocks ni errores. Uso: npm run test:concurrencia-misiones
import { spawn } from 'node:child_process';

const N = Number(process.env.ITER ?? 25);
const CONTAINER = process.env.DB_CONTAINER ?? 'supabase_db_RajitAPP';
const MATCH = 'e2e00000-0000-0000-0000-0000000003aa';
const pid = (n) => `e2e00000-0000-0000-0000-00000000030${n}`;
const uid = (n) => `e2e00000-0000-0000-0000-00000000031${n}`;
const LOCK = 90095;

function psql(sql) {
  return new Promise((resolve) => {
    const p = spawn('docker', ['exec', '-i', CONTAINER, 'psql', '-U', 'postgres', '-X', '-q', '-tA', '-v', 'ON_ERROR_STOP=1']);
    let out = '', err = '';
    p.stdout.on('data', (d) => (out += d));
    p.stderr.on('data', (d) => (err += d));
    p.on('close', (code) => resolve({ code, out: out.trim(), err: err.trim() }));
    p.stdin.end(sql);
  });
}
async function q(sql) {
  const r = await psql(sql);
  if (r.code !== 0) throw new Error(`SQL falló: ${r.err}\n${sql}`);
  return r.out;
}
const asUser = (n, stmt) => `select pg_advisory_lock_shared(${LOCK}); select pg_advisory_unlock_shared(${LOCK});
begin; set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"${uid(n)}","role":"authenticated"}', true);
${stmt};
commit;`;

const stats = { synced: 0, unsynced: 0, runs: 0, ok: 0, deadlocks: 0, violations: 0, unexpected: 0 };
const fail = (msg) => { stats.violations++; console.error('VIOLACIÓN:', msg); };

async function race(ops) {
  const ctl = psql(`select pg_advisory_lock(${LOCK}); select pg_sleep(1.5);`);
  const granted = `select count(*) from pg_locks where locktype = 'advisory' and objid = ${LOCK} and granted and mode = 'ExclusiveLock'`;
  while (await q(granted) !== '1') await new Promise((r) => setTimeout(r, 10));
  const runs = ops.map(([n, stmt]) => psql(asUser(n, stmt)));
  const waiting = `select count(*) from pg_locks where locktype = 'advisory' and objid = ${LOCK} and not granted`;
  let synced = false;
  while (!synced && await q(granted) === '1') synced = Number(await q(waiting)) >= ops.length;
  if (synced) stats.synced++; else stats.unsynced++;
  const res = await Promise.all(runs);
  await ctl;
  for (const r of res) {
    stats.runs++;
    if (r.code === 0) stats.ok++;
    else if (/deadlock/i.test(r.err)) { stats.deadlocks++; console.error('DEADLOCK:', r.err); }
    else { stats.unexpected++; console.error('ERROR INESPERADO:', r.err); }
  }
  return res.map((r) => r.out.split('\n').filter(Boolean).pop() ?? '');
}

async function cleanup() {
  // Partidos de prueba con la ventana anterior al corte de misiones (0095).
  await q(`update private.mission_seed set since = '-infinity';`);
  await q(`delete from public.matches where opponent like 'e2e\\_m%';
           delete from public.players where username like 'e2e\\_m%';
           delete from auth.users where email like 'e2e\\_m%';`);
}

async function seed() {
  await cleanup();
  await q(`insert into auth.users (id, email) values ${[1, 2, 3].map((n) => `('${uid(n)}', 'e2e_m${n}@rajitapp.vercel.app')`).join(', ')};
    insert into public.players (id, user_id, username, display_name, positions, avatar_path, profile_completed, created_at) values
    ${[1, 2, 3].map((n) => `('${pid(n)}', '${uid(n)}', 'e2e_m${n}', '@e2e_m${n}', '{MC}', 'x/a.png', true, now() - interval '400 days')`).join(', ')};
    insert into public.matches (id, played_on, kickoff, opponent, published, finished, voting_closes_at) values
      ('${MATCH}', (now() at time zone 'Europe/Madrid' + interval '12 hours')::date,
       (now() at time zone 'Europe/Madrid' + interval '12 hours')::time, 'e2e_m_rival', true, false, now() + interval '10 days');
    insert into public.match_signups (match_id, player_id, status, signup_role)
    select '${MATCH}', p, 'approved', 'player' from unnest(array['${pid(1)}', '${pid(2)}', '${pid(3)}']::uuid[]) p;`);
}

const mine = `select public.my_mission('${MATCH}')->>'key'`;
const scenarios = {
  // (a) el mismo jugador pide su misión dos veces a la vez: una fila y la misma misión.
  async mismoJugador() {
    await q(`delete from public.mission_assignments where match_id = '${MATCH}'`);
    const [k1, k2] = await race([[1, mine], [1, mine]]);
    const rows = await q(`select count(*) from public.mission_assignments where match_id = '${MATCH}' and player_id = '${pid(1)}'`);
    if (rows !== '1') fail(`a: ${rows} filas`);
    if (!k1 || k1 !== k2) fail(`a: misiones distintas ${k1} / ${k2}`);
  },
  // (b) tres jugadores (uno por duplicado) a la vez: una fila por jugador.
  async variosJugadores() {
    await q(`delete from public.mission_assignments where match_id = '${MATCH}'`);
    const [a, , , a2] = await race([[1, mine], [2, mine], [3, mine], [1, mine]]);
    const rows = await q(`select count(*) || '/' || count(distinct player_id) from public.mission_assignments where match_id = '${MATCH}'`);
    if (rows !== '3/3') fail(`b: filas ${rows}`);
    if (a !== a2) fail(`b: misiones distintas ${a} / ${a2}`);
  },
  // (c) dos pasadas del cron (0121) a la vez que dos jugadores: una fila por jugador.
  async cronYJugadores() {
    await q(`delete from public.mission_assignments where match_id = '${MATCH}'`);
    const cron = 'set local role service_role; select public.mission_cron()';
    await race([[1, cron], [1, mine], [2, mine], [1, cron]]);
    const rows = await q(`select count(*) || '/' || count(distinct player_id) from public.mission_assignments where match_id = '${MATCH}'`);
    if (rows !== '3/3') fail(`c: filas ${rows}`);
  },
};

// Se lee antes de tocar nada: si falla, el script aborta sin modificar since.
const since = await q('select since from private.mission_seed');
try {
  await seed();
  for (const [name, fn] of Object.entries(scenarios)) {
    const before = { ...stats };
    for (let i = 0; i < N; i++) await fn();
    console.log(`${name}: ${N} iteraciones, ops ok ${stats.ok - before.ok}, deadlocks ${stats.deadlocks - before.deadlocks},`
      + ` violaciones ${stats.violations - before.violations}, inesperados ${stats.unexpected - before.unexpected}`);
  }
} finally {
  try {
    await cleanup();
  } finally {
    if (since) await q(`update private.mission_seed set since = '${since}'`); // después de cleanup, que lo pone a -infinity
  }
}
console.log('TOTAL', JSON.stringify(stats));
if (stats.deadlocks || stats.violations || stats.unexpected || stats.unsynced > stats.synced / 10) process.exit(1);
