import Foundation

// Port of src/data/lore.ts.

struct LoreLog: Equatable, Codable {
  let id: Int
  let title: String
  let text: String
}

let LORE_LOGS: [LoreLog] = [
  LoreLog(id: 1, title: "LOG 01/07 · nodo huérfano",
          text: "si lees esto, rompiste el muro sin quemarte. bien. yo no tuve tanta suerte. me decían operadora cero. este cuarto no sale en ningún mapa de ROOT: aquí guardo lo que el kernel borra. toma los fragmentos. a mí ya no me sirven."),
  LoreLog(id: 2, title: "LOG 02/07 · calor",
          text: "el calor no es un bug. lo diseñaron así: mientras más rápido matas, más te pareces a ellos. a 100 °C el sistema te apaga para que no recuerdes lo que viste a 99. yo aprendí a no ventilar."),
  LoreLog(id: 3, title: "LOG 03/07 · nullwall",
          text: "la NULLWALL no protege a la red de nosotros. nos protege de lo que hay del otro lado. cada brecha me quitó un pedazo. contaba mis corazones como quien cuenta los dedos después de una explosión."),
  LoreLog(id: 4, title: "LOG 04/07 · daemons",
          text: "los jefes no son guardias. son copias. PROXY tenía mi voz. FORK caminaba como yo. ROOT los compila con lo que deja cada runner que cae. no mueras aquí abajo: le das material."),
  LoreLog(id: 5, title: "LOG 05/07 · ripperdoc",
          text: "la Ripperdoc vende backups de conciencia a 60 CR. nunca pregunta de quién es la conciencia que te devuelve. yo desperté tres veces. no estoy segura de que la tercera fuera yo."),
  LoreLog(id: 6, title: "LOG 06/07 · sector rosa",
          text: "allá abajo la luz no falla. ROOT apagó las lámparas para no tener que verse. GHOST es lo que queda de alguien que casi lo logra. si lo encuentras, no lo mires mucho tiempo."),
  LoreLog(id: 7, title: "LOG 07/07 · fin de archivo",
          text: "ROOT // KERNEL no es el final. es la puerta. cuando lo venzas, el sistema te dirá que ganaste. fíjate bien quién escribe la pantalla de victoria. — op. cero"),
]
