-- Schock-Turnier – Erweiterung 2: Speichern mit Versionsprüfung (nach schock.sql ausführen, mehrfach ausführbar).
-- Problem vorher: schock_set überschrieb immer den ganzen Stand. Tippten Leitung und Helfer im selben Moment
-- an zwei Tischen, ging eine der beiden Eingaben verloren.
-- Jetzt: Das Gerät schickt mit, auf welchem Stand (rev) seine Änderung beruht. Ist der Server inzwischen weiter,
-- wird nichts überschrieben, sondern der aktuelle Stand zurückgegeben. Die App führt beide Änderungen zusammen
-- und speichert erneut. schock_set bleibt für ältere, noch zwischengespeicherte App-Versionen bestehen.

create or replace function public.schock_set2(p_id uuid, p_state jsonb, p_dev text, p_base bigint) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare r public.schock_turniere; v bigint;
begin
  if private.schock_rolle(p_id) is null then raise exception 'Kein Zugriff' using errcode = '42501'; end if;
  if p_state is null or jsonb_typeof(p_state) <> 'object' or pg_column_size(p_state) > 1500000 then raise exception 'Ungültiger Stand'; end if;
  select * into r from public.schock_turniere where id = p_id for update;
  if r.rev is distinct from p_base then
    return jsonb_build_object('conflict', true, 'rev', r.rev, 'state', r.state);
  end if;
  update public.schock_turniere set state = p_state, rev = rev + 1, by_dev = left(p_dev, 64), updated_at = now(),
    name = coalesce(nullif(left(trim(p_state->>'name'), 120), ''), name)
    where id = p_id returning rev into v;
  return jsonb_build_object('rev', v);
end $$;

revoke all on function public.schock_set2(uuid, jsonb, text, bigint) from public, anon;
grant execute on function public.schock_set2(uuid, jsonb, text, bigint) to authenticated;
