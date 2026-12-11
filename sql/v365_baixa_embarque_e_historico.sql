-- ════════════════════════════════════════════════════════════════════════════
-- TRK PCP — v365: deixa o banco igual ao Projeto A (rodar no SQL Editor do Supabase)
-- Pode rodar quantas vezes quiser: só cria o que falta (if not exists / create or replace).
--
-- 1) Coluna da baixa do embarque (rotas PCP_ — teste de embarque)
-- 2) Funções que gravam o histórico de forma atômica (viagens, CAFs e Retorno de Pallets).
--    Sem elas o app usa um plano B (lê o histórico e regrava), que gasta mais egress e não é atômico.
--    Em 11/12/2026 elas existiam no Projeto A e NÃO existiam no Projeto B.
-- ════════════════════════════════════════════════════════════════════════════

-- 1) Baixa do embarque
alter table public.operacoes add column if not exists baixa_embarque jsonb;
comment on column public.operacoes.baixa_embarque is 'Rotas PCP (teste de embarque): baixa das AWBs por embarque — {m:S|N, mEm, mPor, c:OK|FALHOU, cEm, cPor, b:OK, bEm, bPor}';

-- 2) Histórico atômico — viagens
create or replace function public.fn_append_hist_operacao(p_id text, p_entrada jsonb)
 returns jsonb language plpgsql security definer set search_path to 'public'
as $function$
declare v_combined jsonb; v_len int; v_result jsonb;
begin
  select coalesce(hist,'[]'::jsonb) || jsonb_build_array(p_entrada) into v_combined
  from operacoes where id = p_id for update;
  if v_combined is null then return null; end if;
  v_len := jsonb_array_length(v_combined);
  if v_len > 50 then
    select jsonb_agg(elem order by ord) into v_result
    from jsonb_array_elements(v_combined) with ordinality as t(elem, ord) where ord > v_len - 50;
  else v_result := v_combined; end if;
  update operacoes set hist = v_result where id = p_id;
  return v_result;
end;
$function$;

-- 2) Histórico atômico — CAFs
create or replace function public.fn_append_hist_caf(p_id uuid, p_entrada jsonb)
 returns jsonb language plpgsql security definer set search_path to 'public'
as $function$
declare v_combined jsonb; v_len int; v_result jsonb;
begin
  select coalesce(hist,'[]'::jsonb) || jsonb_build_array(p_entrada) into v_combined
  from cafs where id = p_id for update;
  if v_combined is null then return null; end if;
  v_len := jsonb_array_length(v_combined);
  if v_len > 50 then
    select jsonb_agg(elem order by ord) into v_result
    from jsonb_array_elements(v_combined) with ordinality as t(elem, ord) where ord > v_len - 50;
  else v_result := v_combined; end if;
  update cafs set hist = v_result where id = p_id;
  return v_result;
end;
$function$;

-- 2) Histórico atômico — Retorno de Pallets
create or replace function public.fn_append_hist_retorno_pallets(p_id text, p_entrada jsonb)
 returns jsonb language plpgsql security definer set search_path to 'public'
as $function$
declare v_combined jsonb; v_len int; v_result jsonb;
begin
  select coalesce(hist,'[]'::jsonb) || jsonb_build_array(p_entrada) into v_combined
  from retornos_pallets where id = p_id for update;
  if v_combined is null then return null; end if;
  v_len := jsonb_array_length(v_combined);
  if v_len > 50 then
    select jsonb_agg(elem order by ord) into v_result
    from jsonb_array_elements(v_combined) with ordinality as t(elem, ord) where ord > v_len - 50;
  else v_result := v_combined; end if;
  update retornos_pallets set hist = v_result where id = p_id;
  return v_result;
end;
$function$;

-- Mesmas permissões do Projeto A (o app chama com a chave pública)
grant execute on function public.fn_append_hist_operacao(text, jsonb) to anon, authenticated, service_role;
grant execute on function public.fn_append_hist_caf(uuid, jsonb) to anon, authenticated, service_role;
grant execute on function public.fn_append_hist_retorno_pallets(text, jsonb) to anon, authenticated, service_role;

-- Avisa o PostgREST para enxergar a coluna e as funções novas na hora
notify pgrst, 'reload schema';
