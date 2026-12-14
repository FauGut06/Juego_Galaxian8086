# Galaxy Raid — Galaxian en ensamblador x86 (8086 / MS-DOS)

Clon del arcade **Galaxian** escrito en **ensamblador x86 de 16 bits** (modo real, instrucciones 8086) para MS-DOS. El proyecto parte de un juego **Pong** en ensamblador y lo transforma, paso a paso, en un shooter con enemigos, poderes, sonido y tres modos de juego.

Está diseñado para ejecutarse en el emulador **[DOSBox](https://www.dosbox.com)** (probado con la versión 0.74-3).

> Proyecto académico — Arquitectura de Computadores, Yachay Tech University.

---

## Características

- **3 modos de juego**
  - **Clásico (vs aliens):** 3 oleadas de 26 aliens; se gana al limpiar las 3.
  - **VS IA (1 vs 1):** duelo contra una nave controlada por la computadora.
  - **VS Jugador 2 (1 vs 1):** duelo de dos jugadores en el mismo teclado.
- **3 tipos de enemigos**
  - **Morado:** se balancea de lado a lado en la formación, no dispara.
  - **Verde:** se lanza en picada en línea recta y dispara.
  - **Amarillo:** se lanza en picada persiguiendo al jugador, dispara y suelta un poder al ser destruido.
- **2 poderes**
  - **Rage (celeste):** disparo automático al doble de velocidad (2 disparos/s) durante 8 s.
  - **Shield (rosa):** escudo que absorbe 3 impactos.
- **Sistema de 3 vidas**, con reaparición e invulnerabilidad temporal (la nave parpadea).
- **6 efectos de sonido** por el parlante del PC: disparo del jugador, disparo enemigo, enemigo destruido, muerte del jugador, victoria y game over.
- Ritmo de disparo base de **1 disparo por segundo** (jugador y enemigos).
- Puntaje, récord (high score), HUD con vidas, oleada y estado de los poderes.

---

## Requisitos

- [DOSBox](https://www.dosbox.com) (0.74-3 o superior).
- Ensamblador y enlazador de 16 bits: **MASM + LINK** (o TASM + TLINK) en la misma carpeta que el código.

---

## Compilación y ejecución

1. Colocar en una misma carpeta `GALAXIAN.ASM`, `MASM.EXE` y `LINK.EXE`.
2. En el archivo de opciones de DOSBox, al final, en la sección `[autoexec]`:

   ```ini
   [autoexec]
   mount c RUTA\A\LA\CARPETA
   c:
   ```

3. Dentro de DOSBox, compilar y ejecutar:

   ```
   masm galaxian.asm;
   link galaxian.obj;
   galaxian
   ```

Una vez generado `GALAXIAN.EXE`, basta con escribir `galaxian`. Para que el juego arranque solo al abrir DOSBox, agregar `galaxian` como última línea de `[autoexec]`.

> Si el juego va lento, aumentar la velocidad de DOSBox con **Ctrl+F12**. La velocidad del juego es fija (~18 cuadros por segundo), así que esto solo ayuda si DOSBox no alcanza a procesar cada cuadro.

---

## Controles

| Acción | Jugador 1 | Jugador 2 |
|---|---|---|
| Mover | `A` / `D` (y flechas si no hay Jugador 2) | `←` / `→` |
| Disparar | `ESPACIO` o `W` | `↑` o `ENTER` |
| Volver al menú | `ESC` | `ESC` |

**Menú:** `S` clásico · `A` vs IA · `P` vs Jugador 2 · `E` salir
**Pantalla final:** `R` jugar de nuevo · `E` menú principal

---

## Temas de estudio

El proyecto trabaja directamente con el hardware del PC, sin librerías.

### Movimiento de registros para los puntos
- El puntaje se guarda en una palabra de 16 bits (`SCORE DW`).
- Los puntos de cada enemigo se leen de una tabla indexada por tipo (`TYPE_POINTS[SI]`, con `SI` desplazado a la izquierda porque cada entrada ocupa 2 bytes).
- Si el enemigo estaba en picada, los puntos se duplican con un desplazamiento (`SHL AX,1`).
- La suma usa `ADD` y el *Carry Flag* (`JNC`) para que el puntaje se quede en 65535 en lugar de desbordarse.
- Para mostrarlo, el número se convierte a texto dividiendo entre 10 (`DIV`) y sumando `'0'` (30h) a cada dígito.

### Video (VGA modo 13h)
- Resolución de 320×200 con 256 colores; la memoria de video es lineal y empieza en el segmento `A000h`.
- El píxel (x, y) está en la posición `y*320 + x`, y su valor es un índice de la paleta de colores.
- La pantalla se borra escribiendo directamente en memoria con `REP STOSW` (2 píxeles por instrucción), sincronizado con el retorno vertical del monitor (puerto `3DAh`, bit 3) para reducir el parpadeo.
- Los sprites son mapas de bits de 1 bit por píxel: cada fila se desplaza con `SHL` y el *Carry Flag* decide si se pinta el píxel.
- Comparación con el método original del Pong: reiniciar el modo de video en cada cuadro y pintar píxel por píxel con `INT 10h`.

### Sonido (PC speaker)
- El tono lo genera el **canal 2 del PIT** (temporizador 8253/8254), que divide una señal de 1 193 182 Hz: `frecuencia = 1193182 / divisor`.
- Puertos usados:
  - `43h`: configuración (`0B6h` = canal 2, onda cuadrada).
  - `42h`: divisor, es decir, la nota.
  - `61h`: bits 0 y 1, que encienden y apagan el parlante.
- Cada efecto es una tabla de divisores que se reproduce una nota por cuadro, sin detener el juego, con prioridades entre sonidos.

### Interacción con el teclado
- Rutina propia para la interrupción de hardware **`INT 09h`**: lee el *scan code* del puerto `60h`, donde el bit 7 indica si la tecla se soltó.
- Guarda el estado de cada tecla en una tabla de 128 bytes (`KEY_STATE`), lo que permite moverse y disparar al mismo tiempo.
- Preserva los registros (`PUSH`/`POP`) y encadena al manejador original del BIOS, de modo que `INT 16h` sigue funcionando en los menús.
- El vector original se restaura al salir del programa.

### Otros temas
- Control de tiempo con el reloj de DOS (`INT 21h`, `AH=2Ch`, ~18.2 Hz).
- Detección de colisiones por rectángulos (AABB) con el resultado devuelto en el *Carry Flag*.
- Máquinas de estado para los enemigos.
- Generador de números pseudoaleatorios congruencial lineal de 16 bits.
- Registros de datos de tamaño fijo para naves, enemigos y balas.

---

## Estructura del código

`GALAXIAN.ASM` (2988 líneas en total, 2451 sin comentarios ni líneas en blanco) está organizado en cuatro módulos:

| Módulo | Prefijos | Contenido |
|---|---|---|
| 1. Eventos principales | `EVT_*` `SND_*` `RNG_*` | Bucle del juego, escenas, modos, vidas, victoria/derrota, sonido |
| 2. Interacciones | `INP_*` `PLY_*` `AI_*` `ENM_*` `PU_*` `COL_*` `REACT_*` | Teclado, naves, IA, enemigos, poderes, colisiones |
| 3. Menú | `MENU_*` `UI_*` | Menú principal, pantalla final, textos del HUD |
| 4. Pintado | `GFX_*` | Modo de video, borrado, sprites, texto |

Marcas dentro del código para modificar el juego fácilmente:

| Marca | Significado |
|---|---|
| `[EDIT]` | Valor o tabla ajustable (velocidades, colores, teclas, tiempos, puntos) |
| `[COLOR]` | Índice de color de la paleta VGA |
| `[SFX]` | Punto donde se dispara un efecto de sonido |
| `[NOTE]` | Explicación de una rutina o de un detalle del hardware |
| `[BASE]` | Qué se reutilizó o reemplazó del Pong original |

---

## Créditos y uso de inteligencia artificial

- **Base:** juego Pong en ensamblador 8086, desarrollado siguiendo la serie de tutoriales *"8086 Assembly - Pong"* de **Programming Dimension**.
- **Diseño y desarrollo:** definición de la mecánica del juego (tipos de enemigos, poderes, sistema de vidas, ritmos de disparo y modos de juego), integración y pruebas en DOSBox por el autor.
- **Asistencia de IA (Claude, de Anthropic):** se usó como apoyo en:
  - la corrección de bugs (por ejemplo, la pelota que quedaba atrapada en las paletas, el punto de entrada del programa y la acumulación de teclas en el búfer del BIOS);
  - corrección de implementación de los poderes (Rage y Shield) y de mecánicas nuevas (enemigos, sonido, teclado y modos de duelo), a partir del diseño base  del autor;
  - el cambio del método de pintado de píxeles (de llamadas al BIOS a escritura directa en memoria de video);
  - el comentado del código para facilitar su comprensión;
  - la redacción de este README.

---

## Autor

**Fausto Gabriel Gutiérrez Gomez** — Yachay Tech University
