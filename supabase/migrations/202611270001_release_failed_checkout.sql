create or replace function public.release_checkout_order(p_order_id uuid)
returns void language plpgsql security invoker set search_path = '' as $$
declare v_line record; v_status text;
begin
  select status into v_status from public.orders where id=p_order_id for update;
  if not found or v_status not in ('awaiting_payment','payment_pending') then return; end if;
  for v_line in select variant_id,sum(quantity)::integer quantity from public.order_items where order_id=p_order_id and variant_id is not null group by variant_id order by variant_id loop
    update public.product_variants set reserved_quantity=reserved_quantity-v_line.quantity where id=v_line.variant_id and reserved_quantity>=v_line.quantity;
    if not found then raise exception 'Reserva de estoque inconsistente'; end if;
    insert into public.inventory_movements(variant_id,order_id,reserved_delta,reason,note) values(v_line.variant_id,p_order_id,-v_line.quantity,'release','Checkout não iniciado');
  end loop;
  update public.orders set status='cancelled',payment_status='failed',updated_at=now() where id=p_order_id;
end $$;
revoke all on function public.release_checkout_order(uuid) from public,anon,authenticated;
grant execute on function public.release_checkout_order(uuid) to service_role;
