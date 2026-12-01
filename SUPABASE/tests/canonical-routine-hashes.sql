-- Guard exact canonical source hashes from VATRA candidate migration.
do $verify$
declare r record;
begin
 for r in select * from (values
 ('admin_private.verification_state()','2ed7a74f355ba489a19a6ad42ff8228b'),
 ('admin_private.verification_submit(text)','45124434884f0d593ae9c37d39e9917d'),
 ('admin_private.my_restriction()','d0ef2b1fab0f71d6027de9fee178fa54'),
 ('admin_private."can_read-report-photo"(text,text)','48c6bb70c1e706f3cb1edbaaa7f2f647'),
 ('admin_private.read_data(text,text,text,integer)','8d23a3d509b9cb695588a84fe6f2aabe'),
 ('admin_private.mutate(text,text,text,text)','07bb50c8409add432bf5a0999f4652f8')
 ) v(signature,hash) loop
  if not exists(select 1 from pg_proc p where p.oid=to_regprocedure(r.signature) and md5(p.prosrc)=r.hash) then raise exception 'Canonical ADMIN routine mismatch: %',r.signature; end if;
 end loop;
end
$verify$;
