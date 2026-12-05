# Validación del modelo

Sirve para medir con videos reales qué tan bien la app **cuenta repeticiones** y **detecta errores de
técnica**, y para ver si una mejora del modelo o de los umbrales realmente mejora algo.

```
validacion/
├── videos/            tus videos (no se suben a GitHub)
├── anotaciones.csv    qué pasa en cada video (lo llenan ustedes)
├── codigos.md         códigos de error de cada ejercicio
└── resultados/        reportes de cada medición (ultimo_reporte.md = el más reciente)
```

## 1. Grabar

Con el celular, en horizontal o vertical, videos de **10 a 40 s** (3 a 8 repeticiones).

**Cuántos:** para empezar, por cada ejercicio unos **8 videos**:

| Vista | Técnica correcta | Con errores típicos |
|-------|------------------|---------------------|
| De costado | 2 | 2 |
| De frente | 2 | 2 |

Si pueden, con **al menos 2 personas distintas** (distinta estatura, ropa y sexo). Con 6 ejercicios son
unos 50 videos; se pueden grabar en una tarde.

**Errores típicos a actuar** (uno o dos por video, exagerados pero realistas): ver `codigos.md`. Por
ejemplo, en la sentadilla: no bajar lo suficiente (`SQ_PROFUNDIDAD`), rodillas hacia adentro de frente
(`SQ_VALGO`) o el tronco muy inclinado de costado (`SQ_TRONCO`).

**Condiciones difíciles** (opcional, para saber dónde falla): algunos videos con poca luz, lejos de la
cámara, ropa del color del fondo, contraluz u otra persona pasando por detrás. Se anotan en la columna `condiciones`.

**Encuadre normal:** cámara a la altura de la cadera, a unos 2,5 m, con todo el cuerpo a la vista.

**Nombres:** sin espacios ni tildes, por ejemplo `sentadilla_costado_correcta_p1_01.mp4`.

## 2. Anotar

Copia los videos a `validacion/videos/` y agrega una fila por video en `anotaciones.csv` (se puede
editar con Excel o Google Sheets; separado por coma o por punto y coma):

| Columna | Qué poner | Ejemplo |
|---------|-----------|---------|
| `archivo` | Nombre del video | `sentadilla_costado_correcta_p1_01.mp4` |
| `ejercicio` | `sentadilla`, `zancada`, `curl_biceps_sentado`, `press_hombros_sentado`, `elevacion_lateral` o `sentarse_pararse` | `sentadilla` |
| `vista` | `lateral` (de costado) o `frontal` (de frente) | `lateral` |
| `repeticiones` | Repeticiones **completas** que hay en el video, contadas a mano | `5` |
| `errores` | Códigos de `codigos.md` separados por espacio; **vacío** si la técnica es correcta | `SQ_PROFUNDIDAD SQ_TRONCO` |
| `persona` | Un identificador, sin nombres reales | `p1` |
| `condiciones` | Opcional: `poca_luz`, `lejos`, `contraluz`, `ropa_fondo`, `otra_persona`… separadas por espacio | `poca_luz` |
| `notas` | Lo que quieran | `la 3ª repetición fue más corta` |

Un error se anota si aparece en **al menos una** repetición (así lo informa la app).

## 3. Medir

Con Docker (desde la carpeta del proyecto):

```powershell
.\levantar.ps1 -Validar                  # mide con el modelo preciso (full)
.\levantar.ps1 -Validar --modelo lite    # con el modelo rápido, para comparar
.\levantar.ps1 -Validar --modelo heavy   # con el más preciso (se descarga la primera vez)
.\levantar.ps1 -Validar --demo           # prueba con las animaciones 3D de la app
```

Sin Docker: `cd servidor && python validar.py` (mismas opciones).

La primera vez detecta los puntos de cada video (unos segundos por video) y los guarda en
`validacion/.cache`. Después, si se cambian umbrales en `compartido/ejercicios.json`, la nueva medición
tarda segundos.

## 4. Leer el reporte

`validacion/resultados/ultimo_reporte.md`:

- **Conteo exacto** y **conteo ±1**: % de videos en que contó bien las repeticiones.
- **Precisión de errores**: de los errores que marcó la app, cuántos eran reales. Baja = falsas alarmas
  (le dice a alguien que lo hace mal cuando lo hace bien).
- **Sensibilidad de errores**: de los errores reales, cuántos detectó. Baja = se le pasan.
- **Cuadros con persona**: % del video en que vio el cuerpo completo. Bajo = problemas de encuadre,
  luz o distancia (es un problema de detección, no de las reglas).
- Todo separado **por ejercicio, vista y condición**, más la tabla por **código de error** y la lista
  de **videos para revisar**.

Metas razonables para un prototipo: conteo exacto ≥ 90 %, precisión ≥ 80 % y sensibilidad ≥ 70 %.

## Privacidad

Los videos muestran a personas: **no se suben a GitHub** (están en `.gitignore`), y la herramienta corre
en el computador (en Docker), sin enviar nada a internet. Si graban a otras personas, pidan su
consentimiento para usar los videos solo en esta validación. En `anotaciones.csv` usen identificadores
(`p1`, `p2`), no nombres.

## Primeras mediciones (animaciones 3D)

Con `--demo` (12 videos de las animaciones de la app, técnica correcta, 4 repeticiones cada uno):

| Modelo | Conteo exacto | Tiempo (12 videos) |
|--------|---------------|--------------------|
| `lite` (rápido) | 58 % | 30 s |
| **`full` (el de la app)** | **75 %** | 45 s |
| `heavy` (más preciso, se descarga solo) | 42 % | 105 s |

- Sentadilla, zancada, sentarse y pararse y elevación lateral cuentan perfecto con `full`.
- El **press de hombros no cuenta ninguna**: el codo nunca baja de 115° (el umbral de inicio).
- El **curl de frente** marca errores que no existen: la señal del codo salta cuando el antebrazo
  apunta a la cámara.
- `heavy` no mejora sobre las animaciones (puede ser distinto con personas reales: hay que medirlo con
  `--modelo heavy`).
- **Dos personas en cuadro** (la principal haciendo el ejercicio y otra al lado): contó bien los 4
  videos; el detector se queda con la persona principal. Para medirlo con videos reales, anotar
  `otra_persona` en `condiciones`.

Son hipótesis a confirmar con videos reales antes de cambiar reglas.

### Ajuste del press y el curl (especificación 2.1.0)

Con los puntos de esas mediciones se revisó cuadro a cuadro qué fallaba:

- **Press de hombros:** en la animación, el codo abajo queda en ~118° (el brazo no baja de la
  horizontal) y la repetición solo se cerraba bajo 105°. La señal ahora empieza sobre 132° y termina
  bajo 125°: cuenta igual a quien baja a 90° y también recorridos parciales.
- **Curl de bíceps de frente:** cuando el antebrazo apunta a la cámara, el modelo lee **un** brazo casi
  estirado (140–165°) mientras el otro marca ~95°. Eso subía el promedio, partía repeticiones y daba
  errores falsos. Cambios:
  - Señal `codo_min` (el brazo más flexionado) en vez del promedio.
  - *Recorrido incompleto arriba* (`CU_RANGO_ARRIBA`) solo con la cámara de costado: de frente no se
    mide bien.
  - *Codos despegados* sobre 60° (antes 35°) y *brazos desiguales* sobre 50° (antes 20°): de frente
    solo se marcan los casos claros.

| Modelo `full` | Conteo exacto | Errores falsos |
|---|---|---|
| Antes (2.0.0) | 75 % (9 de 12) | curl: recorrido, codos y asimetría en los 2 videos |
| **Ahora (2.1.0)** | **100 % (12 de 12)** | solo `LU_RODILLA_TRASERA` en 2 de 4 zancadas del hombre (ya estaba; la pierna de atrás queda tapada de costado y marca 141° contra 140°) |

Los umbrales se ajustaron con animaciones, no con personas: hay que confirmarlos con videos reales. En
el curl, el error más común (recorrido corto arriba) solo se detecta con la cámara de costado.
