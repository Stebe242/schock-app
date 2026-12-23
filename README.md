# Schock-Turnier

Turnier-App für das Würfelspiel Schocken: Anmeldung, Auslosung, Vorrunde/Endrunde/Finale als Baukasten,
Spielzettel drucken, Beamer-Ansicht, Rangliste, Schockkönig, Kasse und Urkunden.

**Web-App:** https://stebe242.github.io/schock-app/ · **Website:** https://stebe242.github.io/schock-app/website/ (Quelle: `website/`)

Online mit Konto: eigene Turniere anlegen, Helfer per Link einladen (tragen Ergebnisse ein, scannen Zettel),
Zuschauer-Link ohne Konto. Ohne Konto läuft alles auf einem Gerät.

- `src/schock.html` – die App (dieselbe Datei läuft auch offline und als Claude-Artefakt)
- `node build.js` – baut `index.html` mit der Server-Adresse (gemeinsamer Supabase-Server mit HandwerkerPilot/StagePilot)
- `server/schock.sql` – Tabellen und Funktionen (Präfix `schock_`), `server/schock_2_sync.sql` – Speichern mit Versionsprüfung, `server/schock_selftest.sql` – Prüfung der Zugriffsregeln
- `website/` – Infoseite mit Datenschutzerklärung und Impressum, `vendor/jsQR.js` – QR-Erkennung (Apache-2.0)
- `server/schock-scan/index.ts` – Edge Function zum Auslesen fotografierter Spielzettel
- Einrichtung: siehe `LIESMICH.md`
