<p align="center">
  <img src="Design/AppIcon-1024.png" width="128" alt="Pulito-Symbol">
</p>

<h1 align="center">Pulito</h1>

<p align="center">
  Aufräumen, Platz schaffen und den Mac im Blick behalten – mit Symbol in der Menüleiste.<br>
  Lokal, ohne Account, ohne Abo. Gelöscht wird nie endgültig: alles landet im Papierkorb.
</p>

<p align="center">
  <a href="#download">Download</a> ·
  <a href="#funktionen">Funktionen</a> ·
  <a href="#entwicklung">Entwicklung</a> ·
  <a href="#neue-version-veröffentlichen">Neue Version veröffentlichen</a>
</p>

---

## Funktionen

- **Neue Oberfläche** – jeder Bereich mit eigenem Farbverlauf, Startseite mit Glas-Emblem, Stichpunkten und rundem
  Scan-Knopf; Ergebnisse als Glas-Karten auf dem Verlauf, mit großem runden Aktionsknopf unten (Aufräumen,
  Entfernen, Download entfernen, Deinstallieren, App Store). Seitenleiste mit Abzeichen (z. B. gefundener Müll, Updates) und
  Live-Werten für CPU, RAM und SSD.
- **Rundum-Check** – ein Klick prüft Systemmüll, Schutz, Leistung und App-Updates auf einmal und zeigt eine
  Zusammenfassung mit Karten, die direkt zum jeweiligen Bereich führen.

- **Systemwerte** – Festplatte, Arbeitsspeicher, Prozessor und Akku auf einen Blick. Dazu ein Balkendiagramm, welche
  Ordner deinen Benutzerordner füllen.
- **Systemmüll** – Benutzer-Caches, Protokolle, Xcode-Daten (DerivedData, Geräte-Support, Simulator-Caches),
  npm-/pip-/Gradle-Caches, alte Installationsdateien (DMG, PKG) in Downloads und Mail-Anhänge. Vor dem Aufräumen
  siehst du jede Datei und wählst selbst aus.
- **Schutz** – Schutzscan in zwei Teilen:
  - *Sicherheitseinstellungen:* Gatekeeper, Systemintegritätsschutz, FileVault, Firewall, Stand von Apples
    Virenschutz XProtect und automatische Sicherheitsupdates – mit Knopf direkt zur passenden Einstellung.
  - *Funde:* bekannte Adware-, Scareware- und Malware-Familien (z. B. Adload, Pirrit, Shlayer, MacKeeper) in
    Hintergrunddiensten, Apps und Library-Ordnern; Dienste, die aus `/tmp`, `/Users/Shared` oder versteckten Ordnern
    starten; Programme mit ungültiger Signatur; verwaiste Dienste; installierte Konfigurationsprofile.
    Funde lassen sich direkt in den Papierkorb verschieben.
  - Kein Ersatz für einen Virenscanner mit Signatur-Datenbank – den Grundschutz übernimmt XProtect.
- **Leistung** – Leistungsscan wie bei CleanMyMac:
  - *Zustand:* Speicherdruck, Auslagerung (Swap), Zeit seit dem letzten Neustart, freier Speicherplatz, Temperatur
    bzw. Drosselung, Stromsparmodus, Anzahl der Hintergrunddienste und Spotlight – jeweils mit Bewertung und Tipp.
  - *Größte Verbraucher:* Programme nach Prozessor- und Speicherverbrauch, mit allen Hilfsprozessen zusammengefasst;
    Apps lassen sich direkt beenden.
  - *Wartung:* DNS-Cache leeren, Arbeitsspeicher freigeben, Vorschau-Cache zurücksetzen, „Öffnen mit“-Liste neu
    aufbauen, Schriften-Cache leeren, Finder und Dock neu starten, lokale Time-Machine-Schnappschüsse ausdünnen,
    Spotlight-Index neu aufbauen. Aufgaben mit 🔒 fragen über macOS nach dem Admin-Passwort.
- **Internet** – Speedtest mit dem in macOS eingebauten `networkQuality` über Apple-Server: Download, Upload,
  Latenz und Reaktionsfähigkeit unter Last (RPM), WLAN-Signal und Verbindungsrate zum Router, eine Übersicht
  „Reicht für …“ (4K, Videocalls, Gaming …) und ein Verlauf der letzten 20 Messungen.
- **Updates** – App-Updater wie bei CleanMyMac: prüft alle Apps auf neue Versionen über den **App Store**
  (per App-Store-Nummer), die **Sparkle-Update-Feeds** der Hersteller, **GitHub-Releases** und **Update-Server** von
  Electron-Apps sowie **Homebrew**-Casks. Zeigt verfügbare Updates mit alter und neuer Version und startet sie auf
  dem passenden Weg (App Store öffnen, App mit Updater öffnen, Homebrew-Upgrade). Erkennt Apps, die sich selbst
  aktualisieren (Chrome, Microsoft, Electron-Apps …), und App-Store-Apps, die es dort nicht mehr gibt.
  Dafür fragt Pulito bei Apple und den Update-Servern der Hersteller die aktuelle Version ab – keine persönlichen Daten.
- **Cloud** – Cloud-Bereinigung für iCloud Drive, Google Drive, OneDrive, Dropbox & Co.: zeigt, welche Cloud-Dateien
  auf dem Mac Platz belegen, und entfernt per **Download entfernen** nur die lokale Kopie – die Datei bleibt in der
  Cloud und lädt beim Öffnen wieder herunter. Filter nach letzter Nutzung. Erkennt auch Dienste im Modus „Spiegeln“
  (z. B. Google Drive in `~/Meine Ablage`), zeigt deren Größe und erklärt, wie man auf „Streamen“ umstellt.
  In der App und im Bericht steht statt des Cloud-Ordnernamens (der z. B. die E-Mail-Adresse enthält) nur der Dienstname.
- **Große Dateien** – Platzfresser ab 100 MB, 500 MB, 1 GB oder 5 GB finden, auf Wunsch nur solche, die seit Monaten
  nicht benutzt wurden.
- **Deinstallieren** – eine App samt ihrer Reste in `~/Library` (Application Support, Caches, Einstellungen,
  Container, gespeicherter Zustand …) entfernen. Apple-Apps werden nicht angezeigt.
- **Autostart** – Hintergrunddienste (LaunchAgents/-Daemons) anzeigen, eigene Agenten entfernen, Anmeldeobjekte
  in den Systemeinstellungen öffnen.
- **Bericht für deine KI** – jede Scan-Ansicht hat einen Knopf **Bericht**, die Übersicht einen **Gesamtbericht**
  (führt fehlende Scans vorher aus). Der Bericht ist Markdown mit Tabellen und einer Anleitung für die KI:
  *Für KI kopieren* und in ChatGPT, Claude & Co. einfügen, oder *Als Datei sichern …* (`.md`) und hochladen.
  Die KI erklärt dann, was einzelne Dateien und Dienste sind und ob man sie löschen kann.
  Enthalten sind nur Namen, Pfade, Größen und Signaturen (Benutzerordner als `~`), keine Dateiinhalte.
  Auch per Terminal: `/Applications/Pulito.app/Contents/MacOS/Pulito --report ~/Desktop/bericht.md`
- **Menüleiste** – CPU-Last direkt im Symbol, beim Klick CPU, RAM, freier Speicher, Akku, Systemmüll und Schutzstatus.
- **Automatische Updates** über [Sparkle](https://sparkle-project.org) – neue Versionen kommen von selbst.

### Sicherheit

- Nichts wird endgültig gelöscht: Pulito verschiebt alles in den **Papierkorb**.
- Systemordner (`/System`, `/usr`, `/bin` …) und die Hauptordner im Benutzerordner werden nie angefasst.
- Vor jedem Aufräumen eine Vorschau und eine Rückfrage.
- Für Mail-Anhänge und manche Container braucht Pulito **Festplattenvollzugriff**
  (*Systemeinstellungen › Datenschutz & Sicherheit › Festplattenvollzugriff*). Ohne ihn werden diese Ordner einfach übersprungen.

## Download

Die aktuelle Version gibt es unter [Releases](https://github.com/Pascal12892/Pulito/releases/latest):
`Pulito-<Version>.dmg` öffnen und Pulito in „Programme“ ziehen.

Pulito ist ohne Apple-Entwicklerkonto signiert. Beim ersten Start daher **Rechtsklick › Öffnen** wählen
(oder in *Systemeinstellungen › Datenschutz & Sicherheit* auf „Trotzdem öffnen“ klicken). Danach startet
die App normal und aktualisiert sich selbst.

Voraussetzung: macOS 14 Sonoma oder neuer.

## Entwicklung

Swift Package mit SwiftUI, keine Xcode-Projektdatei nötig.

```bash
swift run                    # zum Ausprobieren (ohne Updater)
Scripts/package-app.sh       # baut build/Pulito.app und dist/Pulito-<Version>.dmg
open build/Pulito.app
```

| Datei | Inhalt |
| --- | --- |
| `Sources/Pulito/PulitoApp.swift` | Einstieg: Hauptfenster, Menüleiste, Einstellungen |
| `Sources/Pulito/SystemMonitor.swift` | CPU, RAM, Speicher, Akku |
| `Sources/Pulito/Scanners.swift` | Systemmüll, große Dateien, App-Reste, Autostart |
| `Sources/Pulito/ProtectionScanner.swift` | Schutzscan: Sicherheitseinstellungen, Adware, Signaturen |
| `Sources/Pulito/CloudScanner.swift` | Cloud-Bereinigung: lokale Kopien finden und entladen |
| `Sources/Pulito/PerformanceScanner.swift` | Leistungsscan, größte Verbraucher, Wartungsaufgaben |
| `Sources/Pulito/AppUpdater.swift` | App-Updater: App Store, Sparkle, GitHub, Homebrew |
| `Sources/Pulito/SpeedTest.swift` | Internet-Speedtest mit networkQuality, Verlauf |
| `Sources/Pulito/Report.swift` | Bericht als Markdown für KI, Export |
| `Sources/Pulito/FileUtils.swift` | Größen, Papierkorb, geschützte Pfade |
| `Sources/Pulito/UpdateService.swift` | Sparkle-Updates |
| `Sources/Pulito/Views/` | Oberfläche |
| `Resources/Info.plist` | Version, Bundle-ID, Update-Feed |
| `appcast.xml` | Update-Liste, die installierte Apps abfragen |

## Neue Version veröffentlichen

1. Änderungen machen und testen.
2. Kurze Notizen schreiben, z. B. `notes.md`:
   ```markdown
   Schnellerer Scan.
   - **Systemmüll:** findet jetzt auch Homebrew-Downloads
   - Fehler beim Deinstallieren behoben
   ```
3. Veröffentlichen:
   ```bash
   Scripts/release.sh 1.1 notes.md
   ```
   Das Skript setzt Version und Build-Nummer, baut die DMG, signiert sie mit dem Update-Schlüssel aus dem
   Schlüsselbund (Konto `de.pascallupo.MacPutz`), trägt sie in `appcast.xml` ein, pusht und legt das
   GitHub-Release an. Installierte Apps finden das Update innerhalb eines Tages von selbst
   (oder sofort über *Pulito › Nach Updates suchen …*).

> Der private Update-Schlüssel liegt nur im Schlüsselbund dieses Macs. Ohne ihn können keine Updates
> mehr signiert werden – sichern mit
> `.build/artifacts/sparkle/Sparkle/bin/generate_keys --account de.pascallupo.MacPutz -x schluessel.txt`
> (die Datei sicher aufbewahren, nicht ins Repository legen).

## Name

Bis Version 1.3 hieß die App **MacPutz**. Die interne Kennung (`de.pascallupo.MacPutz`) ist geblieben, damit
Updates, Einstellungen und der Update-Schlüssel weiter funktionieren. Eine installierte `MacPutz.app` benennt sich
nach dem Update beim ersten Start selbst in `Pulito.app` um.

## Lizenz

[PolyForm Noncommercial 1.0.0](LICENSE) – frei für private und nicht-kommerzielle Nutzung.
