// Los 156 trofeos hasta 0096 tienen icono 3D en /public/trophies/<key>.webp; los de Fase B (0097) y Fase C (0103) usan su emoji
// hasta que tengan icono (quitarlos de EMOJI_ONLY al añadir el .webp).
const EMOJI_ONLY = new Set(
  ("romeo_julieta tom_jerry relaciones_publicas el_solitario triangulo_amoroso el_mediador rey_vestuario oveja_negra " +
    "panini coleccionista_compulsivo carton_a_galactico nino_de_oro carta_galactica hombre_perfecto madera_futbolista " +
    "reciclable promesa_incumplida otra_epoca licencia_para_jugar agente_007 ethan_hunt mision_imposible infiltrado " +
    "agente_profesional agente_perfecto mortadelo filemon la_tia agente_expediente operacion_rescate agente_millonario " +
    "agente_elegido objetivo_cumplido agente_desautorizado su_majestad agente_todoterreno portadista el_tertuliano " +
    "sin_comentarios censurado viral bufon_mediatico " +
    // Fase C (0103)
    "los_elegidos icono_club album_completo primera_alfombra noche_gloria noche_pesadilla alfombra_mia acaparador_gala triplete antitriplete coleccionista_estatuillas dinastia renacimiento decadencia amado_odiado primer_paso hombre_palabra vendedor_humo matricula_honor repite_curso obj_legendario alumno_aventajado ultimo_suspiro deberes_verano palabra_honor promesas_electorales currante perfeccionista coleccionista_excusas contra_pronostico remontada_academica rehabilitado primer_mes_gloria primer_mes_verguenza dueno_calendario trimestre_perfecto trimestre_terror empleado_mes funcionario_fracaso cambio_turno despido_improcedente mes_perfecto mes_maldito acaparador_mensual coleccionista_calendarios revelacion_permanente decepcion_permanente mesias_navidad grinch propositos_ano_nuevo dos_caras_mes " +
    // A8 (0107)
    "gladiador espartaco maximo_decimo_meridio invicto_retos saco_retos tu_padre paternidad_confirmada complejo_inferioridad el_cobarde nadie_me_quiere el_pacificador el_atracador la_ruina coleccionista_retos la_venganza esta_pasando modo_dios forma_elegido perfeccion_forma codigo_rojo desahuciado ultimo_aliento resurreccion_divina heroe_villano ave_fenix titanic fuego_eterno edad_hielo incombustible cuesta_abajo mi_mejor_version termometro_roto hombre_record dueno_historia orgullo_libros verguenza_libros jekyll_libros " +
  // Humómetro y El Rajitas (0119)
  "humo_primera humo_calculadora humo_bola humo_nostradamus humo_realista humo_promesas humo_vendedor humo_industrial humo_perfil_bajo humo_pinocho humo_mercadillo humo_discurso humo_silencio humo_resurreccion humo_personalidad humo_archivo humo_oraculo humo_bocas humo_globo prensa_momento prensa_rosa prensa_mourinho prensa_mala prensa_estrella prensa_protegido humo_bano " +
    // Retos, contrato y objetivos v2 (0131)
    "sin_miedo_exito cobrador_frac hacienda_me_persigue john_wick verdugo mucho_ruido justicia_poetica contrato_primero contrato_negociador contrato_blindado contrato_intocable contrato_franquicia contrato_patrimonio contrato_expediente contrato_segunda contrato_resurreccion contrato_estable contrato_ascensor contrato_despacho contrato_coleccion contrato_abismo obj_galactico obj_sin_miedo " +
    // Misiones (0134)
    "agente_camaleon enemigo_rutina contra_viento especialista_redencion " +
    // Progreso (0160)
    "xp_first_step xp_not_new xp_veteran xp_halfway xp_75 xp_100 xp_p1 xp_p2 xp_p3 xp_p5 xp_p10 xp_speedrun xp_addict xp_100k xp_500k xp_intensive xp_worker xp_voter xp_multi " +
    // ADN (0163)
    "adn_t_cert adn_t_mutant adn_t_protected adn_t_clone adn_t_faithful adn_t_metamorphosis adn_t_reverse adn_t_frankenstein adn_t_double adn_t_chameleon adn_t_missing adn_t_dominant adn_t_selection adn_t_extinction " +
    // La sala de rajadas (0164)
    "raj_risa raj_comedia raj_amen raj_fuego raj_unanime raj_variedad raj_influencer raj_boca raj_centro raj_publico raj_silencio raj_estado raj_jornada raj_pulitzer raj_hemeroteca raj_doble raj_viral " +
    // Votación (0165)
    "vot_baja vot_alta vot_otro_partido vot_consenso " +
    // Forma, récords, mensuales y Museo (0171)
    "forma_carrusel forma_inmutable forma_por_encima forma_se_busca forma_regreso_rey forma_regreso_cono forma_mil_caras forma_momento forma_farolillo forma_desempolvado forma_pieza_museo record_guinness record_patrimonio record_inamovible record_reconquista record_inmejorable record_destructor record_usurpador record_destronado record_historica record_olvidar record_fuera_libros record_historia_viva mes_ultimo_baile mes_vacaciones mes_aspirante mes_maldicion mes_ano_vida museo_promesa museo_finalista museo_casa museo_discurso museo_discurso_blanco museo_academia museo_sentencia museo_reivindicacion museo_humo museo_apocalipsis museo_cambio_bando").split(" "),
);

// Animación al pulsar el trofeo (keyframes en globals.css); por defecto "boing".
export const TROPHY_ANIM: Record<string, string> = {
  torpe: "fall",
  capucha_al_bus: "fly", pillo: "fall", metepatas: "shake", sergio_ramos: "fly", deja_intentarlo: "sad",
  nueve_mm: "kick", francotirador: "kick", triple_20: "zoom", salmonete: "wobble", juninho: "fly",
  puskas: "flip", rogerio_ceni: "kick", puchimbol: "punch", amigos_bronco: "boing", estatua: "freeze",
  t_rex: "boing", el_pupas: "wobble", sinverguenza: "fly", willy_fog: "fly",
  mvp_1: "spin", mvp_3: "spin", goat: "spin", el_elegido: "spin", pep_guardiola: "spin",
  rajado: "sad", saco_boxeo: "punch", juanma_miranda: "sad", bocas: "shake", rey_tangana: "shake",
  rompepiernas: "kick", pablo_alfaro: "kick", vaya_dia_1: "wobble", vaya_dia_3: "wobble",
  mejor_amigo: "boing", hermanos_otra_madre: "boing", juan_palomo: "kick", impecable: "zoom",
  chupapollas: "wobble", caza_tesoros: "spin", cristobal_colon: "spin", francesco: "shake",
  el_bitcoin: "fly", lehman_brothers: "fall", gary_neville: "sad", mano_de_dios: "spin", el_7_1: "wobble",
  hat_trick: "zoom", la_manita: "punch", cristiano_ronaldo: "kick", el_cartero: "fly", casillas: "freeze",
  cajero_automatico: "shake", persona_non_grata: "shake", activo_toxico: "fall", wallapop: "fall",
  black_friday: "fall", nuevo_messi: "spin", fichaje_del_siglo: "fly", el_mesias: "spin", san_iker: "freeze",
  pepe: "punch", el_experimento: "sad", haz_las_maletas: "sad", montana_rusa: "wobble", neo: "flip",
};

export function TrophyIcon({ k, emoji, className }: { k: string; emoji?: string; className?: string }) {
  if (EMOJI_ONLY.has(k) && emoji) {
    return <span className={`inline-flex items-center justify-center text-3xl ${className ?? "h-9 w-9"}`}>{emoji}</span>;
  }
  // eslint-disable-next-line @next/next/no-img-element
  return <img src={`/trophies/${k}.webp`} alt="" className={className ?? "inline-block h-9 w-9"} />;
}
