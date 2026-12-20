# Schock-Turnier online einrichten (einmalig, ca. 10 Minuten)

Alles läuft auf dem gemeinsamen Supabase-Projekt der Pilot-Apps (`whvisvecfcaicujadtkn`).
Es kommen nur neue Tabellen und Funktionen mit dem Namen `schock_…` dazu – HandwerkerPilot und StagePilot bleiben unverändert.
Die Konten sind dieselben: Wer schon ein Pilot-Konto hat, kann sich auch hier damit anmelden.

## 1. Datenbank
1. https://supabase.com/dashboard → Projekt öffnen → **SQL Editor** → **New query**
2. Inhalt von `server/schock.sql` einfügen → **Run**. Erwartet: „Success. No rows returned“.
3. Danach ebenso `server/schock_2_sync.sql` (Speichern mit Versionsprüfung – sonst können gleichzeitige Eingaben verloren gehen).
4. Zur Kontrolle `server/schock_selftest.sql` einfügen → **Run**. Erwartet in den Meldungen: **ALLE SCHOCK-TESTS OK** (es wird nichts gespeichert).

## 2. Zettel scannen (optional)
1. **Edge Functions** → **Deploy a new function** → **Via Editor**, Name genau: `schock-scan`
2. Inhalt von `server/schock-scan/index.ts` einfügen → **Deploy**
3. Bei der Funktion unter **Details** den Schalter **„Verify JWT“ ausschalten** (die Funktion prüft selbst, ob jemand zum Turnier gehört).
4. **Edge Functions → Secrets** → `ANTHROPIC_API_KEY` = dein Schlüssel von https://platform.claude.com (beginnt mit `sk-ant-`).
   Optional `SCHOCK_MODEL` (Standard: `claude-sonnet-5-5`).
   Limit: 150 Scans pro Stunde und Turnier. Ein Zettel kostet ca. 1–3 Cent.

## 3. Web-App veröffentlichen
GitHub → Repository `schock-app` → **Settings** → **Pages** → Source: **Deploy from a branch**, Branch **main**, Ordner **/ (root)** → Save.
Nach 1–2 Minuten läuft die App unter https://stebe242.github.io/schock-app/

## Benutzung
- Anmelden oder Konto anlegen → **Neues Turnier**. Ein Turnier, das schon ohne Konto auf dem Gerät liegt, lässt sich mit einem Tipp übernehmen.
- Menü → **Helfer & Zuschauer**: Helfer-Link erzeugen und verschicken (gilt 30 Tage, für beliebig viele Helfer).
  Helfer tragen Ergebnisse ein und scannen Zettel; Auslosen, Einstellungen und Spieler ändern darf nur die Turnierleitung.
- **Zuschauer-Link**: zeigt Tische und Tabelle live wie am Beamer, ohne Konto. Ausschalten oder neu erzeugen jederzeit möglich.
- iPhone: Safari → Teilen → **Zum Home-Bildschirm** → startet im Vollbild mit Würfel-Symbol. PC: F11 = Vollbild.

## Grenzen
- Gleichzeitige Eingaben auf mehreren Geräten werden zusammengeführt. Nur wenn zwei Geräte genau dasselbe Feld unterschiedlich setzen, gewinnt das zuletzt speichernde.
- Spielzettel haben online einen QR-Code: Handy-Kamera → der Tisch öffnet sich zum Eintragen; beim Zettel-Scannen erkennt die App den Tisch daran (ein Foto pro Zettel).
- Die Daten der Turniere sind – anders als bei den Pilot-Apps – nicht Ende-zu-Ende-verschlüsselt (Zuschauer-Link braucht lesbare Daten). Es stehen nur Spielernamen und Ergebnisse darin.
- Passwort vergessen: zurzeit nur über das Supabase-Dashboard (Authentication → Users).
- Höchstens 50 Turniere pro Konto, 40 Mitglieder pro Turnier.

## Weiterentwickeln
`src/schock.html` ändern → `node build.js` → committen. Server-Änderungen als neue SQL-Datei in `server/`.
