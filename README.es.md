# Parallex

[English](README.md) · [한국어](README.ko.md) · [简体中文](README.zh-Hans.md) · [繁體中文](README.zh-Hant.md) · [日本語](README.ja.md) · **Español** · [Deutsch](README.de.md)

Abre un documento desde el Finder y edítalo con su aplicación de Windows en una ventana del Mac. Parallex ejecuta Windows con UTM en un Mac con chip de Apple. Permite abrir HWP y HWPX en Hancom Hangul, DOC y DOCX en Word, XLS y XLSX en Excel y PPT y PPTX en PowerPoint.

## Editar y guardar un documento de Hangul

![Un archivo HWPX del Finder se abre en su propia ventana del Mac. Hancom Hangul se ejecuta en segundo plano en una máquina virtual de Windows en UTM y ⌘S guarda los cambios en el original.](docs/images/document-workflow.png)

En el Finder, elige **Abrir con → Parallex** para un archivo HWPX. El documento se abre en su propia ventana del Mac. Hancom Hangul se ejecuta en segundo plano en una máquina virtual de Windows alojada en UTM en ese mismo Mac. Pulsa ⌘S para guardar los cambios en el original sin compartir la carpeta.

<details>
<summary>Ver capturas de Hancom Hangul y del Finder</summary>

Edita en Hangul sin mover el archivo a una carpeta compartida

[![Weekly Plan.hwpx abierto en Hancom Hangul en el Mac, con la ruta del original visible en el menú de estado de guardado](docs/screenshots/hangul-editor.png)](docs/screenshots/hangul-editor.png)

Tras guardar con ⌘S, usa el menú de estado de guardado para mostrar el original actualizado en el Finder.

[![El Finder muestra el archivo Weekly Plan.hwpx guardado en su carpeta original](docs/screenshots/finder-original.png)](docs/screenshots/finder-original.png)

</details>

## Comparación de funciones

| Criterio | Parallex | WinDinghy | Parallels Desktop Standard |
|---|:---:|:---:|:---:|
| **Usar la aplicación gratis sin límite de tiempo** | **O** | **O** | **X** · prueba de 14 días |
| **Editar un solo documento sin compartir toda su carpeta y guardar los cambios en el original del Mac** | **O** | — | — |
| Abrir un documento directamente desde el Finder con una aplicación de Windows | **O** | **X** · el lanzador solo abre la aplicación | **O** |
| Ver solo la ventana de la aplicación en el Mac, sin mostrar el escritorio de Windows | **O** · Hancom Hangul, Word, Excel y PowerPoint | **O** | **O** |
| Seguir usando una máquina virtual de Windows ya instalada en UTM | **O** | **O** · modo avanzado | **X** · utiliza su propia máquina virtual |

**O** indica que la función está disponible, **X** que no está disponible y **—** que no se ha verificado. La gratuidad se refiere a la aplicación. Las licencias de Windows, Hancom Hangul y Microsoft Office se obtienen por separado. [Guía de WinDinghy](https://github.com/chrisskurda/windinghy/blob/7b65b3a050fefcba629f38b4d6a25f4148e3ea61/README.md) · [Prueba de Parallels Desktop](https://www.parallels.com/products/desktop/trial/)

## Instalación y configuración

1. En un Mac con chip de Apple y macOS 27.2 o posterior, abre la imagen DMG para arm64 y arrastra **Parallex** a **Aplicaciones**. Expulsa la imagen y abre la aplicación instalada. Esta versión preliminar lleva una firma ad hoc y carece de notarización de Apple. [Descargas y sumas de comprobación](https://github.com/byunggilljoe/parallex/releases/latest)
2. Abre la guía de primeros pasos e instala UTM. Conecta una máquina virtual existente con Windows 11 Arm o crea una con una ISO para Arm64. [UTM](https://getutm.app/) · [Windows 11 Arm64](https://www.microsoft.com/software-download/windows11arm64)
3. Comparte una carpeta del Mac con permisos de lectura y escritura mediante SPICE WebDAV en UTM. Inicia sesión en Windows e instala las herramientas de invitado de UTM y las aplicaciones de ofimática que vayas a usar. Desde el asistente de configuración de Windows de Parallex, instala o actualiza los componentes de integración de documentos.

Para iniciar sesión automáticamente al arrancar Windows, inicia sesión una vez y abre **Windows → Inicio de sesión automático en Windows** en Parallex. Introduce la contraseña de tu cuenta de Windows en Microsoft Autologon dentro de la máquina virtual y pulsa **Enable**. Para desactivarlo, vuelve a abrir la herramienta y pulsa **Disable**. Quien pueda arrancar la máquina virtual podrá usar esa cuenta.

## Abrir, editar y guardar

- En el Finder, haz clic con el botón secundario en un archivo y elige **Abrir con → Parallex**. En la ventana principal de Parallex, usa **⌘O** para abrir un archivo o elige una aplicación para crear un documento.
- Pulsa **⌘S** para guardar. Para documentos fuera de la carpeta compartida, archivos de Word abiertos desde el Finder y archivos de más de 50 MB, Parallex usa una copia de trabajo en Windows y sincroniza los cambios con el original del Mac. Puedes consultar el destino en la barra de título.
- Para guardar una copia sincronizada con otro nombre, pulsa **⌘⇧S** y guárdala junto a la copia de trabajo en Windows. El nuevo archivo aparecerá junto al original en el Mac. Si se modifica el original en ambos sistemas por separado, Parallex conserva la versión de Windows en otro archivo.
- Usa **⌘C** y **⌘V** para copiar y pegar texto e imágenes. Si activas la pausa automática, Parallex espera un minuto después de cerrar la última ventana de documento y comprueba si hay operaciones de guardado o transferencias pendientes antes de pausar Windows. La máquina virtual se reanuda al abrir otro documento.

En una pantalla Retina, el visor solicita más píxeles cuando la conexión directa es compatible. Si ya elegiste una opción en **Visualización**, se respeta esa preferencia. El área de trabajo de Windows limita la resolución disponible. Puedes ajustar la resolución de la máquina virtual en **Configuración → Sistema → Pantalla** de Windows.

## Idioma de la interfaz

En el primer inicio, Parallex usa el primer idioma compatible de la lista de idiomas preferidos de macOS. Si no encuentra ninguno, usa el inglés. Elige **Español** en **Primeros pasos → Idioma** o en **Ajustes y herramientas → Idioma** en la ventana principal. Selecciona **Idioma del sistema** para volver a usar la preferencia de macOS. Las ventanas abiertas se actualizan y la selección se conserva para la próxima sesión. El idioma de Windows y el de las aplicaciones de ofimática se configuran por separado.

## Uso responsable

Necesitas tus propias licencias de Windows y de las aplicaciones de ofimática. Te corresponde activarlas y cumplir sus condiciones y las normas de tu organización. Windows y los componentes de integración pueden acceder a los documentos de la carpeta compartida. Elige una carpeta que tengas permiso para compartir. Guarda copias de seguridad independientes de los archivos importantes y comprueba el original del Mac antes de borrar la copia de trabajo o restaurar una instantánea de la máquina virtual.

## Compilar desde el código fuente

Instala las herramientas de línea de comandos de Xcode y ejecuta `./build.sh` en la raíz del repositorio para compilar la aplicación. Usa `./scripts/package.sh` para generar la imagen DMG y su suma SHA-256 en `dist/`.
