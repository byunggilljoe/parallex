# Parallex

[English](README.md) · [한국어](README.ko.md) · [简体中文](README.zh-Hans.md) · [繁體中文](README.zh-Hant.md) · [日本語](README.ja.md) · [Español](README.es.md) · **Deutsch**

Mit Parallex öffnest du Dokumente im Finder und bearbeitest sie in ihrer Windows-Anwendung in einem eigenen Fenster auf dem Mac. Windows läuft dabei in UTM auf einem Mac mit Apple-Chip. HWP- und HWPX-Dateien lassen sich in Hancom Hangul öffnen, DOC und DOCX in Word, XLS und XLSX in Excel sowie PPT und PPTX in PowerPoint.

## Ein Hangul-Dokument bearbeiten und speichern

![Eine HWPX-Datei aus dem Finder öffnet sich in einem eigenen Mac-Fenster. Im Hintergrund läuft Hancom Hangul in einer Windows-VM in UTM. ⌘S speichert die Änderungen in der Originaldatei.](docs/images/document-workflow.png)

Wähle im Finder für eine HWPX-Datei **Öffnen mit → Parallex**. Du bearbeitest das Dokument in einem eigenen Mac-Fenster. Auf demselben Mac läuft Hancom Hangul im Hintergrund in einer Windows-VM in UTM. Mit ⌘S speicherst du die Änderungen in der Originaldatei, ohne ihren Ordner freizugeben.

<details>
<summary>Screenshots von Hancom Hangul und dem Finder anzeigen</summary>

In Hangul bearbeiten, ohne die Datei in einen freigegebenen Ordner zu verschieben

[![Weekly Plan.hwpx in Hancom Hangul auf dem Mac. Das Menü für den Speicherstatus zeigt den Pfad zur Originaldatei auf dem Mac.](docs/screenshots/hangul-editor.png)](docs/screenshots/hangul-editor.png)

Nach dem Speichern mit ⌘S kannst du dir die aktualisierte Originaldatei über das Menü für den Speicherstatus im Finder anzeigen lassen.

[![Die gespeicherte Datei Weekly Plan.hwpx im ursprünglichen Ordner im Finder](docs/screenshots/finder-original.png)](docs/screenshots/finder-original.png)

</details>

## Funktionsvergleich

| Auswahlkriterium | Parallex | WinDinghy | Parallels Desktop Standard |
|---|:---:|:---:|:---:|
| **Die App ohne Zeitlimit kostenlos nutzen** | **O** | **O** | **X** · 14 Tage kostenlos testen |
| **Ein einzelnes Dokument bearbeiten und Änderungen im Mac-Original speichern, ohne den ganzen Ordner freizugeben** | **O** | — | — |
| Ein Dokument direkt aus dem Finder in einer Windows-App öffnen | **O** | **X** · der Starter öffnet nur die App | **O** |
| Nur das App-Fenster auf dem Mac anzeigen, ohne den Windows-Desktop einzublenden | **O** · Hancom Hangul, Word, Excel und PowerPoint | **O** | **O** |
| Eine vorhandene Windows-VM in UTM weiterverwenden | **O** | **O** · im erweiterten Modus | **X** · verwendet eine eigene VM |

**O** bedeutet verfügbar, **X** bedeutet nicht verfügbar und **—** bedeutet nicht geprüft. Die Preisangabe gilt für die App. Für Windows, Hancom Hangul und Microsoft Office brauchst du separate Lizenzen. [WinDinghy-Dokumentation](https://github.com/chrisskurda/windinghy/blob/7b65b3a050fefcba629f38b4d6a25f4148e3ea61/README.md) · [Testversion von Parallels Desktop](https://www.parallels.com/products/desktop/trial/)

## Installation und Einrichtung

1. Öffne auf einem Mac mit Apple-Chip und macOS 27.2 oder neuer die DMG-Datei für arm64. Ziehe **Parallex** in den Ordner **Programme**, wirf das Image aus und öffne die installierte App. Diese Vorschauversion ist ad hoc signiert und wurde von Apple noch nicht notarisiert. [Downloads und Prüfsummen](https://github.com/byunggilljoe/parallex/releases/latest)
2. Öffne die Einführung und installiere UTM. Verbinde eine vorhandene virtuelle Maschine mit Windows 11 Arm oder erstelle eine neue mit einer Arm64-ISO-Datei. [UTM](https://getutm.app/) · [Windows 11 Arm64](https://www.microsoft.com/software-download/windows11arm64)
3. Gib in UTM einen Mac-Ordner über SPICE WebDAV zum Lesen und Schreiben frei. Melde dich in Windows an und installiere die UTM-Gastwerkzeuge und die gewünschten Office-Anwendungen. Installiere oder aktualisiere dann im Windows-Einrichtungsassistenten von Parallex die Hilfsprogramme für Dokumente.

Für die automatische Anmeldung beim Start melde dich einmal in Windows an und öffne in Parallex Home **Windows → Automatische Windows-Anmeldung**. Gib dein Windows-Kennwort im Microsoft-Tool Autologon in der VM ein und wähle **Enable**. Mit **Disable** schaltest du die Funktion wieder aus. Wer die VM starten kann, kann dieses Konto nutzen.

## Dokumente öffnen, bearbeiten und sichern

- Klicke im Finder mit der rechten Maustaste auf eine Datei und wähle **Öffnen mit → Parallex**. Im Hauptfenster öffnest du mit **⌘O** ein vorhandenes Dokument. Wähle eine Anwendung, um ein neues Dokument anzulegen.
- Drücke **⌘S** zum Speichern. Für Dateien außerhalb des freigegebenen Ordners, aus dem Finder geöffnete Word-Dateien und Dateien über 50 MB verwendet Parallex eine Arbeitskopie in Windows. Gespeicherte Änderungen werden mit der Originaldatei auf dem Mac synchronisiert. In der Titelleiste kannst du den Speicherort prüfen.
- Um eine synchronisierte Datei unter einem neuen Namen zu speichern, drücke **⌘⇧S** und speichere sie unter Windows neben der Arbeitskopie. Die neue Datei erscheint auf dem Mac neben dem Original. Bei unabhängigen Änderungen auf beiden Systemen sichert Parallex die Windows-Version in einer gesonderten Datei.
- Mit **⌘C** und **⌘V** kannst du Text und Bilder kopieren und einfügen. Wenn die automatische Pause aktiviert ist, wartet Parallex nach dem Schließen des letzten Dokumentfensters eine Minute und prüft ausstehende Speicher- und Übertragungsvorgänge. Beim nächsten Öffnen eines Dokuments wird die virtuelle Maschine fortgesetzt.

Auf einem Retina-Display fordert der Viewer bei einer kompatiblen Direktverbindung automatisch mehr Pixel an. Eine gespeicherte Auswahl im Menü **Darstellung** hat Vorrang. Die verfügbare Arbeitsfläche von Windows begrenzt die Auflösung. Unter **Einstellungen → System → Anzeige** kannst du die Bildschirmauflösung der VM ändern.

## Sprache der Benutzeroberfläche

Beim ersten Start verwendet Parallex die erste unterstützte Sprache aus den bevorzugten Sprachen von macOS. Gibt es keine Übereinstimmung, erscheint die Oberfläche auf Englisch. Wähle unter **Erste Schritte → Sprache** oder im Hauptfenster unter **Einstellungen und Werkzeuge → Sprache** die Option **Deutsch**. Mit **Systemsprache** folgst du wieder den Einstellungen von macOS. Die Änderung wird in offenen Parallex-Fenstern übernommen und bleibt beim nächsten Start erhalten. Windows und die Office-Anwendungen haben eigene Spracheinstellungen.

## Verantwortung bei der Nutzung

Du brauchst eigene Lizenzen für Windows und deine Office-Anwendungen. Du bist dafür verantwortlich, sie zu aktivieren und die Lizenzbedingungen sowie die Vorgaben deiner Organisation einzuhalten. Windows und die Hilfsprogramme haben Zugriff auf den freigegebenen Mac-Ordner. Wähle einen Ordner, den du freigeben darfst. Sichere wichtige Dokumente separat und prüfe die Mac-Datei, bevor du eine Arbeitskopie löschst oder die virtuelle Maschine auf einen früheren Sicherungspunkt zurücksetzt.

## Aus dem Quellcode bauen

Installiere die Xcode Command Line Tools. Führe im Stammverzeichnis des Repositorys `./build.sh` aus, um die App zu erstellen. Mit `./scripts/package.sh` erzeugst du das DMG und seine SHA-256-Prüfsumme im Verzeichnis `dist/`.
