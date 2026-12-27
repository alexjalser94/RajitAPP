// Concurrencia real de retos (0090) contra el stack LOCAL de Supabase (Docker). Sin dependencias.
// Cada operación es una conexión psql distinta (set role authenticated + request.jwt.claims); una barrera
// con advisory lock las suelta a la vez. Invariantes: como máximo un reto aceptado por jugador y partido,
// valor conservado (sum market_extras = 0), sin deadlocks ni errores inesperados. Uso: npm run test:concurrencia
import { spawn } from 'node:child_process';

const N = Number(process.env.ITER ?? 25);
const CONTAINER = process.env.DB_CONTAINER ?? 'supabase_db_RajitAPP';
const MATCH = 'e2e00000-0000-0000-0000-0000000000aa';
const MATCH2 = 'e2e00000-0000-0000-0000-0000000000ab';
const NOBODY = '00000000-0000-0000-0000-000000000000';
const P = { A: 1, B: 2, C: 3, D: 4, ADM: 5 };
const pid = (n) => `e2e00000-0000-0000-0000-00000000010${n}`;
const uid = (n) => `e2e00000-0000-0000-0000-00000000000${n}`;
const LOCK = 90090;
const OK_ERRORS = [
  'Ese reto ya no está pendiente.', 'Alguno de los dos ya tiene un reto aceptado en este partido.',
  'Ya tienes un reto aceptado en este partido.', 'Ese jugador ya tiene un reto aceptado en este partido.',
  'Ya tienes una solicitud de reto pendiente en este partido.', 'El partido está cancelado.',
  'Los retos se cierran al empezar el partido.',
  'Alguno de los dos no tiene valor de mercado suficiente para ese importe.',
];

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

// Lanza las operaciones a la vez: el controlador retiene el lock exclusivo hasta que todas esperan.
async function race(ops) {
  // Docker en Windows no reenvía stdin hasta EOF: el controlador retiene el lock un tiempo fijo y sale.
  const ctl = psql(`select pg_advisory_lock(${LOCK}); select pg_sleep(${Number(process.env.BARRIER_S ?? 4)});`);
  const granted = `select count(*) from pg_locks where locktype = 'advisory' and objid = ${LOCK} and granted and mode = 'ExclusiveLock'`;
  while (await q(granted) !== '1') await new Promise((r) => setTimeout(r, 10));
  const runs = ops.map(([n, stmt]) => psql(asUser(n, stmt)));
  const waiting = `select count(*) from pg_locks where locktype = 'advisory' and objid = ${LOCK} and not granted`;
  let synced = false;
  while (!synced && await q(granted) === '1') synced = Number(await q(waiting)) >= ops.length;
  if (synced) stats.synced++; else stats.unsynced++;
  const res = await Promise.all(runs);
  await ctl;
  return res;
}

const stats = { synced: 0, unsynced: 0, runs: 0, ok: 0, expectedErr: 0, deadlocks: 0, violations: 0, unexpected: 0 };
const fail = (msg) => { stats.violations++; console.error('VIOLACIÓN:', msg); };

function classify(res, label) {
  for (const r of res) {
    stats.runs++;
    if (r.code === 0) { stats.ok++; continue; }
    if (/deadlock/i.test(r.err)) { stats.deadlocks++; console.error(`DEADLOCK [${label}]:`, r.err); continue; }
    if (OK_ERRORS.some((m) => r.err.includes(m))) { stats.expectedErr++; continue; }
    stats.unexpected++; console.error(`ERROR INESPERADO [${label}]:`, r.err);
  }
}

async function checkInvariants(label) {
  const dup = await q(`select count(*) from (select p from public.challenges c, unnest(array[c.sender_id, c.receiver_id]) p
                        where c.match_id = '${MATCH}' and c.status = 'accepted' group by p having count(*) > 1) x`);
  if (dup !== '0') fail(`${label}: jugador con ${dup} retos aceptados a la vez`);
  const pend = await q(`select count(*) from public.challenges a join public.challenges b
                         on a.match_id = b.match_id and a.status = 'accepted' and b.status = 'pending'
                        and (b.sender_id in (a.sender_id, a.receiver_id) or b.receiver_id in (a.sender_id, a.receiver_id))
                        where a.match_id = '${MATCH}'`);
  if (pend !== '0') fail(`${label}: pendiente vivo de un jugador con aceptado`);
  const sum = await q(`select coalesce(sum(delta), 0) from public.market_extras(null)`);
  if (Number(sum) !== 0) fail(`${label}: valor no conservado (sum extras = ${sum})`);
}

const send = (to, mod = 'paquetes') => `select public.challenge_send('${MATCH}', '${pid(to)}', '${mod}', 1)`;
const respond = (id) => `select public.challenge_respond('${id}', true)`;

async function reset() {
  await q(`delete from public.challenges where match_id in ('${MATCH}', '${MATCH2}');
           update public.matches set cancelled = false where id in ('${MATCH}', '${MATCH2}');`);
}
async function pending(from, to, match = MATCH, stake = 1) {
  return q(`insert into public.challenges (match_id, sender_id, receiver_id, modality, stake)
            values ('${match}', '${pid(from)}', '${pid(to)}', 'paquetes', ${stake}) returning id`);
}

async function cleanup() {
  // Solo lo propio (prefijo e2e_c): no pisa los datos de otros specs.
  await q(`delete from public.matches where opponent like 'e2e\\_c%';
           delete from public.players where username like 'e2e\\_c%';
           delete from auth.users where email like 'e2e\\_c%';`);
}

async function seed() {
  await cleanup();
  const ids = Object.values(P);
  await q(`insert into auth.users (id, email) values ${ids.map((n) => `('${uid(n)}', 'e2e_c${n}@rajitapp.vercel.app')`).join(', ')};
    insert into public.players (id, user_id, username, display_name, positions, avatar_path, profile_completed, is_admin, created_at) values
    ${ids.map((n) => `('${pid(n)}', '${uid(n)}', 'e2e_c${n}', '@e2e_c${n}', '{MC}', 'x/a.png', true, ${n === P.ADM}, now() - interval '400 days')`).join(', ')};
    insert into public.matches (id, played_on, kickoff, opponent, published, finished, voting_closes_at) values
      ('${MATCH}', current_date + 3, '20:00', 'e2e_c_rival', true, false, now() + interval '10 days'),
      ('${MATCH2}', current_date + 4, '20:00', 'e2e_c_rival2', true, false, now() + interval '11 days');
    insert into public.match_signups (match_id, player_id, status, signup_role)
    select m, p, 'approved', 'player' from unnest(array['${MATCH}', '${MATCH2}']::uuid[]) m,
           unnest(array['${pid(1)}', '${pid(2)}', '${pid(3)}', '${pid(4)}']::uuid[]) p;
    -- A falta a 28 partidos terminados con alineación (-3 € cada uno): vale 16 €, solo cabe un reto de 10 €.
    insert into public.matches (id, played_on, kickoff, opponent, published, finished, goals_for, goals_against, voting_closes_at)
    select ('e2e00000-0000-0000-0000-000000000' || (200 + n))::uuid, current_date - 100 - n, '20:00', 'e2e_c_lastre' || n, true, true, 0, 0, now() - interval '50 days'
      from generate_series(1, 28) n;
    insert into public.attendance (match_id, player_id, role)
    select m.id, '${pid(P.ADM)}', 'played' from public.matches m where m.opponent like 'e2e\\_c\\_lastre%';`);
  const v = await q(`select public.challenge_value('${pid(P.A)}')`);
  if (!(Number(v) >= 10 && Number(v) < 20)) throw new Error(`seed: valor de A inesperado (${v})`);
}

const scenarios = {
  // (a) A→B, C→A y D→B pendientes; B acepta A y D, A acepta C, todo a la vez.
  async aceptarCruzado() {
    await reset();
    const ab = await pending(P.A, P.B), ca = await pending(P.C, P.A), db = await pending(P.D, P.B);
    classify(await race([[P.B, respond(ab)], [P.A, respond(ca)], [P.B, respond(db)]]), 'a');
    // A-B comparte jugador con C-A y D-B; C-A y D-B son disjuntos: 1 (A-B) o 2 (C-A y D-B) aceptados.
    const acc = await q(`select string_agg(id::text, ',' order by id) from public.challenges where match_id = '${MATCH}' and status = 'accepted'`);
    const ok = acc === ab || acc === [ca, db].sort().join(',');
    if (!ok) fail(`a: aceptados incoherentes ${acc}`);
  },
  // (b) aceptar y retirar el mismo reto a la vez.
  async aceptarRetirar() {
    await reset();
    const ab = await pending(P.A, P.B);
    classify(await race([[P.B, respond(ab)], [P.A, `select public.challenge_withdraw('${ab}')`]]), 'b');
    const st = await q(`select status from public.challenges where id = '${ab}'`);
    if (!['accepted', 'withdrawn'].includes(st)) fail(`b: estado incoherente ${st}`);
  },
  // (c) cancelar el partido mientras se envía y se acepta.
  async cancelarEnvio() {
    await reset();
    const ab = await pending(P.A, P.B);
    const res = await race([[P.B, respond(ab)], [P.C, send(P.D)], [P.ADM, `select public.set_match_cancelled('${MATCH}', true)`]]);
    classify(res, 'c');
    if (res[2].code !== 0) fail(`c: la cancelación falló: ${res[2].err}`);
    // Lo que se cuela antes del cierre debe haber pasado su validación con el partido aún abierto (serializado por for update).
    const bad = await q(`select count(*) from public.challenges c join public.matches m on m.id = c.match_id
                          where c.match_id = '${MATCH}' and not m.cancelled`);
    if (bad !== '0') fail('c: el partido no quedó cancelado');
  },
  // (d) A acepta a la vez dos retos de 10 € en partidos distintos con valor para uno solo: valor libre >= 0.
  async cruzadoPartidos() {
    await reset();
    const b = await pending(P.B, P.A, MATCH, 10), c = await pending(P.C, P.A, MATCH2, 10);
    classify(await race([[P.A, respond(b)], [P.A, respond(c)]]), 'd');
    const free = await q(`select public.challenge_free_value('${pid(P.A)}', '${NOBODY}')`);
    if (Number(free) < 0) fail(`d: valor libre de A negativo (${free})`);
  },
};

try {
  await seed();
  for (const [name, fn] of Object.entries(scenarios)) {
    const before = { ...stats };
    for (let i = 0; i < N; i++) { await fn(); await checkInvariants(name); }
    console.log(`${name}: ${N} iteraciones, ops ok ${stats.ok - before.ok}, rechazos esperados ${stats.expectedErr - before.expectedErr},`
      + ` deadlocks ${stats.deadlocks - before.deadlocks}, violaciones ${stats.violations - before.violations}, inesperados ${stats.unexpected - before.unexpected}`);
  }
} finally {
  await cleanup();
}
console.log('TOTAL', JSON.stringify(stats));
if (stats.deadlocks || stats.violations || stats.unexpected || stats.unsynced > stats.synced / 10) process.exit(1);
