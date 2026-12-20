-- Prüft die Zugriffsregeln der Schock-Tabellen mit simulierten Benutzern. Alles wird zurückgerollt.
-- Ausführen im SQL Editor NACH schock.sql. Erwartet: am Ende "ALLE SCHOCK-TESTS OK".
begin;
do $$
declare a uuid; b uuid; c uuid; t uuid; inv uuid; j jsonb; tok text; ok boolean; v bigint;
begin
  select id into a from auth.users order by id limit 1 offset 0;
  select id into b from auth.users order by id limit 1 offset 1;
  select id into c from auth.users order by id limit 1 offset 2;
  if c is null then raise notice 'Für den Test werden mindestens 3 Benutzer in auth.users gebraucht – übersprungen'; return; end if;

  set local role authenticated;
  perform set_config('request.jwt.claim.sub', a::text, true);
  t := public.schock_neu('Testturnier', '{"name":"Testturnier","players":[]}'::jsonb, 'Chef');
  j := public.schock_get(t); if (j->>'rolle') <> 'leitung' or j->>'view_token' is null then raise exception 'T1 Leitung sieht Turnier'; end if;
  v := public.schock_set(t, '{"name":"Testturnier","players":[{"id":"x"}]}'::jsonb, 'devA'); if v <> 2 then raise exception 'T2 rev'; end if;
  j := public.schock_get(t, 2); if not (j ? 'same') then raise exception 'T3 same'; end if;
  inv := public.schock_einladen(t, 'helfer'); tok := public.schock_get(t)->>'view_token';
  begin perform * from public.schock_turniere; raise exception 'T4 Tabelle lesbar'; exception when insufficient_privilege then null; end;

  perform set_config('request.jwt.claim.sub', b::text, true);
  begin perform public.schock_get(t); raise exception 'T5 Fremder liest'; exception when insufficient_privilege then null; end;
  begin perform public.schock_set(t, '{}'::jsonb, 'x'); raise exception 'T6 Fremder schreibt'; exception when insufficient_privilege then null; end;
  if public.schock_scan_ok(t) then raise exception 'T7 Fremder scannt'; end if;
  if jsonb_array_length(public.schock_liste()) <> 0 then raise exception 'T8 Fremder sieht Liste'; end if;
  if public.schock_beitreten(inv, 'Helfer B') <> t then raise exception 'T9 beitreten'; end if;
  j := public.schock_get(t); if (j->>'rolle') <> 'helfer' or j->>'view_token' is not null then raise exception 'T10 Helfer-Rolle'; end if;
  v := public.schock_set(t, '{"name":"Testturnier","players":[{"id":"y"}]}'::jsonb, 'devB'); if v <> 3 then raise exception 'T11 Helfer schreibt'; end if;
  if not public.schock_scan_ok(t) then raise exception 'T12 Helfer scannt'; end if;
  -- Versionsprüfung (schock_set2): veralteter Stand überschreibt nicht, sondern liefert den aktuellen zurück
  j := public.schock_set2(t, '{"name":"Testturnier","players":[{"id":"alt"}]}'::jsonb, 'devB', 2);
  if not coalesce((j->>'conflict')::boolean, false) or (j->>'rev')::bigint <> 3 or (j->'state'->'players'->0->>'id') <> 'y' then raise exception 'T12a Konflikt erkannt'; end if;
  j := public.schock_set2(t, '{"name":"Testturnier","players":[{"id":"y"},{"id":"z"}]}'::jsonb, 'devB', 3);
  if (j->>'rev')::bigint <> 4 or j ? 'conflict' then raise exception 'T12b passender Stand speichert'; end if;
  begin perform public.schock_einladen(t); raise exception 'T13 Helfer lädt ein'; exception when insufficient_privilege then null; end;
  begin perform public.schock_loeschen(t); raise exception 'T14 Helfer löscht'; exception when insufficient_privilege then null; end;
  begin perform public.schock_zuschauer(t, false); raise exception 'T15 Helfer Zuschauerlink'; exception when insufficient_privilege then null; end;
  begin perform public.schock_entfernen(t, a); raise exception 'T16 Helfer entfernt'; exception when insufficient_privilege then null; end;

  set local role anon; perform set_config('request.jwt.claim.sub', '', true);
  j := public.schock_zuschauen(tok); if (j->'state'->'players'->0->>'id') <> 'y' then raise exception 'T17 Zuschauer liest'; end if;
  j := public.schock_zuschauen('falsch'); if not (j ? 'error') then raise exception 'T18 falscher Token'; end if;
  begin perform public.schock_get(t); raise exception 'T19 anon get'; exception when insufficient_privilege then null; end;

  set local role authenticated; perform set_config('request.jwt.claim.sub', a::text, true);
  perform public.schock_zuschauer(t, false);
  set local role anon; perform set_config('request.jwt.claim.sub', '', true);
  if not (public.schock_zuschauen(tok) ? 'error') then raise exception 'T20 Zuschauer aus'; end if;

  set local role authenticated; perform set_config('request.jwt.claim.sub', a::text, true);
  if jsonb_array_length(public.schock_mitglieder_liste(t)) <> 2 then raise exception 'T21 Mitgliederliste'; end if;
  perform public.schock_entfernen(t, b);
  perform set_config('request.jwt.claim.sub', b::text, true);
  begin perform public.schock_get(t); raise exception 'T22 Entfernter liest'; exception when insufficient_privilege then null; end;
  perform set_config('request.jwt.claim.sub', a::text, true);
  perform public.schock_loeschen(t);
  if jsonb_array_length(public.schock_liste()) <> 0 then raise exception 'T23 gelöscht'; end if;
  raise notice 'ALLE SCHOCK-TESTS OK';
end $$;
rollback;
