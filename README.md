# AI Lookup para KOReader

Plugin de KOReader que, al seleccionar una palabra o frase mientras lees,
consulta a un modelo de IA gratuito su **significado general** y su
**significado dentro del contexto** (el párrafo donde aparece).

Al seleccionar texto aparece un botón **AI Lookup** en el menú de resaltado y,
desde KOReader v2026.07, también en la ventana del diccionario.
Al pulsarlo, el plugin envía a la IA:

- la palabra o frase seleccionada,
- las palabras que la rodean (`Context words`, por defecto 40 antes y 40 después),
- el título y autor del libro (si el EPUB los incluye),
- el idioma en el que quieres la respuesta.

Y muestra la respuesta en un visor desplazable.

Usa por defecto **Groq**, que es gratuito, no pide tarjeta y solo necesita pegar
una API key. También sirve cualquier proveedor con API compatible con OpenAI
(Gemini, OpenRouter, etc.), cambiando el endpoint y el modelo.

## Instalación

Como en cualquier otro plugin de KOReader: deja la carpeta `ai_lookup.koplugin`
dentro de la carpeta `plugins` de KOReader (la que está junto a `reader.lua`).
Después reinicia KOReader y, si hace falta, actívalo en
**Herramientas → Gestión de complementos**.

La ruta debe quedar así:

```
.../koreader/plugins/ai_lookup.koplugin/main.lua
```

### Con git (recomendado)

Desde la carpeta `plugins` de KOReader:

```
git clone https://github.com/jpestanasalinas/ai_lookup.koplugin.git
```

### Con ZIP

Descarga el ZIP del repositorio y extrae la carpeta `ai_lookup.koplugin` en
`plugins/`.

## Configuración (la forma más simple)

1. Crea una cuenta gratuita en <https://console.groq.com> y genera una API key
   en <https://console.groq.com/keys>.
2. En KOReader, abre el menú **Buscar → AI Lookup settings** y pulsa
   **Set API key** para pegarla.
3. Listo. Mantén los valores por defecto de modelo y endpoint.

Opcionalmente, desde el mismo menú puedes cambiar:

- **Model**: por defecto `openai/gpt-oss-120b` (Groq retiró
  `llama-3.3-70b-versatile` el 2026-08-16). Desde este menú puedes **elegir
  entre los modelos disponibles para tu API key** (se consultan al proveedor) o
  escribirlo manualmente.
- **API endpoint**: por defecto el de Groq.
- **Answer language**: por defecto, el idioma de la interfaz de KOReader (o
  `English` si no está en la lista). Puedes elegir otro de una lista de idiomas
  comunes o escribirlo manualmente; el que guardes se mantiene aunque cambies el
  idioma de KOReader.
- **Answer style**: `Dictionary` (por defecto) pide la respuesta con forma de
  entrada de diccionario; `Explanation` recupera el estilo anterior (una
  explicación general y otra del contexto). Pulsa el botón para alternar.
- **Output format**: `Formatted` (por defecto) muestra negritas, cursiva y
  listas renderizadas; `Plain text` muestra texto sin formato. Útil si tu
  dispositivo muestra etiquetas HTML en crudo (p. ej. algunos Kindle).
- **Context words**: cuántas palabras de contexto se envían (por defecto 40).

### Alternativa: archivo de configuración

Si prefieres un archivo, renombra `configuration.lua.sample` a
`configuration.lua` y rellena los valores. Los ajustes guardados desde el menú
tienen prioridad sobre este archivo.

El archivo se lee una vez al iniciar KOReader: reinícialo después de editarlo.
Si tiene errores, el plugin lo avisa indicando la línea (nunca muestra su
contenido) y lo ignora.

## Uso

1. Abre un libro.
2. Mantén pulsada una palabra. Si se abre el diccionario, pulsa **AI Lookup**
   en su ventana.
3. Para una frase, arrastra sobre ella y pulsa **AI Lookup** en el menú de
   resaltado. Ese menú también sale con una sola palabra si arrastras un poco.
4. Espera unos segundos: verás la respuesta. Puedes copiarla con **Copy**.

Con **Save as note** se resalta la selección y la respuesta se guarda, en texto
plano, como nota de ese resaltado. Si el resaltado ya tiene una nota, puedes
añadir la respuesta al final (**Append**), sustituirla (**Replace**) o cancelar.

El botón de la ventana del diccionario requiere KOReader v2026.07 o posterior;
en versiones anteriores usa el menú de resaltado. Solo aparece cuando la palabra
consultada es la seleccionada en el libro, porque es la única de la que hay
contexto: no sale en Wikipedia, en búsquedas escritas a mano ni al consultar una
palabra de una definición.

### Estilo de diccionario

Con el estilo `Dictionary` (por defecto) la respuesta se muestra en una ventana
propia, compuesta como la entrada de un diccionario impreso: lema, etimología,
acepciones numeradas (máximo 3) con su categoría y un ejemplo en *cursiva*,
sinónimos, antónimos y, al final, el sentido en el pasaje que estás leyendo:

```
efímero, ra
Del gr. ephḗmeros 'de un día'.

1. adj. Pasajero, de corta duración. «La fama es efímera»
2. adj. Que dura un solo día. «Una flor efímera»
Sin. fugaz, breve.
Ant. duradero.

◆ En este pasaje (acep. 1): ...
```

El tamaño de letra es el que tengas en los diccionarios de KOReader. Con
`Output format: Plain text` la misma entrada se muestra sin formato en el visor
de texto. Si el modelo no devuelve la entrada en el formato esperado, se muestra
su respuesta tal cual. El botón **Copy** copia el texto sin marcas de formato.

## Respuestas guardadas

Cada respuesta correcta se guarda en el dispositivo. Si repites una consulta con
la misma selección, contexto, libro, modelo, endpoint, idioma y estilo, se
muestra al momento, sin conexión ni gasto de cuota, con el título
**AI Lookup (saved)**. El botón **Ask again** repite la consulta y sustituye la
respuesta guardada.

Se conservan las 100 respuestas más recientes, en
`settings/ai_lookup_cache.lua`. Para borrarlas, usa **AI Lookup settings →
Clear saved answers**.

## Actualización desde el propio dispositivo

El plugin puede actualizarse solo, sin conectar el dispositivo al ordenador:

1. Abre **Buscar → AI Lookup settings → Check for updates (v…)**.
2. Si hay una versión nueva, confirma **Update**. Se descarga e instala sola.
3. Reinicia KOReader cuando te lo pida.

La versión instalada es la que aparece en el propio menú. La comprobación es
manual: nunca se conecta a internet por su cuenta.

- La actualización conserva tu archivo `configuration.lua` (la API key).
- **Si instalaste el plugin con `git clone`**, actualiza con `git pull` desde la
  carpeta del plugin; la actualización automática está desactivada en ese caso
  para no borrar el repositorio.
- Puedes cancelar tocando la pantalla mientras se descarga; el reemplazo de
  archivos ya no se interrumpe.
- Si algo falla durante la instalación, el plugin restaura la versión anterior.
  Si tampoco puede restaurarla, te indica en qué carpeta ha quedado la copia.

## Otros proveedores gratuitos (compatible con OpenAI)

- **Google Gemini** (nivel gratuito):
  - endpoint: `https://generativelanguage.googleapis.com/v1beta/openai/chat/completions`
  - modelo: `gemini-3.8-flash`
  - API key gratis en <https://aistudio.google.com/apikey>
  - [lista oficial de modelos](https://ai.google.dev/gemini-api/docs/models)
- **OpenRouter** (modelos `:free`):
  - endpoint: `https://openrouter.ai/api/v1/chat/completions`
  - modelo: uno que termine en `:free`, p. ej. `google/gemma-4-31b-it:free`
  - API key en <https://openrouter.ai/keys>
  - [lista oficial de modelos gratuitos](https://openrouter.ai/models?max_price=0)

Cambia el endpoint y el modelo en **AI Lookup settings**, y usa la API key del
proveedor correspondiente.

Los proveedores retiran modelos con el tiempo. Si un ejemplo deja de funcionar,
usa **Choose model from available list**, que consulta los modelos disponibles
para tu API key, o revisa la lista oficial del proveedor.

## Notas

- La respuesta se obtiene en segundo plano (en un subproceso), así que la
  interfaz sigue respondiendo y puedes cancelar la consulta tocando la pantalla
  mientras aparece «Consulting the AI…».
- Compatible con Kindle, Kobo, PocketBook y Android.
- La API key se guarda en el dispositivo, en `settings/ai_lookup.lua`.
  No la compartas.
- Este plugin envía tu selección y su contexto a un servicio externo. Tenlo en
  cuenta si lees contenido sensible.

## Traducciones

La interfaz sigue el idioma de KOReader. El texto base está en inglés y hay
traducción al español (`l10n/es.po`); en los demás idiomas se muestra en inglés,
salvo los textos que KOReader ya traduce.

Para añadir un idioma, copia `l10n/es.po` con el código que usa KOReader (p. ej.
`fr.po` o `pt_BR.po`) y traduce cada `msgstr`, sin cambiar los marcadores `%1` y
`%2`. No hace falta compilar el archivo.

## Desarrollo

Desde la raíz del repositorio:

```
luacheck .
luajit spec/run.lua
```

Las pruebas solo necesitan LuaJIT;
[luacheck](https://github.com/lunarmodules/luacheck) se instala aparte.
GitHub Actions ejecuta ambas en cada pull request y en `main`.

## Estructura

```
ai_lookup.koplugin/
├── _meta.lua                 # metadatos del plugin
├── main.lua                  # lógica e interfaz del plugin
├── ai_lookup_api.lua         # peticiones al modelo y lista de modelos
├── ai_lookup_task.lua        # tareas de red en segundo plano
├── ai_lookup_answercache.lua # respuestas guardadas
├── ai_lookup_apierror.lua    # mensajes de error de la API
├── ai_lookup_netrequest.lua  # peticiones HTTP comunes
├── ai_lookup_textutil.lua    # Markdown y recorte del contexto
├── ai_lookup_dictentry.lua   # entrada de diccionario: lectura y composición
├── ai_lookup_dictview.lua    # ventana de la entrada de diccionario
├── ai_lookup_notesave.lua    # guardar la respuesta como nota
├── ai_lookup_updater.lua     # actualización desde el dispositivo
├── ai_lookup_i18n.lua        # carga de las traducciones
├── l10n/                     # traducciones de la interfaz (es.po)
├── spec/                     # pruebas
├── configuration.lua.sample  # configuración opcional (copiar a configuration.lua)
├── LICENSE                   # licencia MIT
└── README.md
```

Los módulos llevan el prefijo `ai_lookup_` porque KOReader comparte `require()` entre
todos los plugins: un nombre genérico podría chocar con el de otro.

## Licencia

AI Lookup se distribuye bajo la [licencia MIT](LICENSE).
