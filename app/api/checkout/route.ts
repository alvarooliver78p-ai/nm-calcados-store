import { NextRequest, NextResponse } from "next/server";
import { getSupabaseAdmin } from "@/lib/supabase/admin";
import { getStripeTestClient } from "@/lib/stripe";
import { getSupabaseServer } from "@/lib/supabase/server";
import { hasExpectedOrigin } from "@/lib/security/origin";
export const runtime = "nodejs";
export async function POST(req: NextRequest) {
  let orderId: string | undefined;
  try {
    if (!hasExpectedOrigin(req)) return NextResponse.json({ error: "Origem não permitida." }, { status: 403 });
    const body = await req.json();
    const email = String(body.email ?? "").trim().toLowerCase();
    const recipient = String(body.recipient ?? "").trim();
    const postalCode = String(body.postalCode ?? "").replace(/\D/g, "");
    const street = String(body.street ?? "").trim();
    const number = String(body.number ?? "").trim();
    const city = String(body.city ?? "").trim();
    const state = String(body.state ?? "").trim().toUpperCase();
    const items = Array.isArray(body.items) ? body.items : [];
    if (!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email) || !recipient || postalCode.length !== 8 || !street || !number || !city || !/^[A-Z]{2}$/.test(state) || !items.length || items.length > 20) return NextResponse.json({ error:"Confira seus dados de contato, entrega e sacola." }, { status:400 });
    const cleanItems = items.map((i:any)=>({variant_id:String(i.variantId),quantity:Number(i.quantity)}));
    if(cleanItems.some((i:any)=>!/^\w{8}-(\w{4}-){3}\w{12}$/.test(i.variant_id)||!Number.isInteger(i.quantity)||i.quantity<1||i.quantity>10)) return NextResponse.json({ error:"Itens inválidos." },{status:400});
    const supabase = getSupabaseAdmin();
    const auth = await getSupabaseServer().catch(()=>null);
    const user = auth ? (await auth.auth.getUser()).data.user : null;
    if (user?.email && user.email.toLowerCase() !== email) return NextResponse.json({ error:"Use o e-mail da sua conta para associar o pedido corretamente." }, { status:400 });
    const { data, error } = await supabase.rpc("create_order_from_cart", { p_customer_id:user?.id ?? null, p_customer_email:email, p_shipping_address:{recipient,postal_code:postalCode,street,number,complement:String(body.complement??""),city,state,country:"BR"}, p_items:cleanItems });
    if(error) throw error;
    const order = data?.[0]; if(!order) throw new Error("Não foi possível reservar os itens.");
    orderId = order.id;
    const stripe = getStripeTestClient();
    const { data: lines, error: lineError } = await supabase.from("order_items").select("product_name_snapshot,sku_snapshot,size_snapshot,quantity,unit_price_cents").eq("order_id",order.id);
    if(lineError) throw lineError;
    const site = process.env.NEXT_PUBLIC_SITE_URL || req.nextUrl.origin;
    const session = await stripe.checkout.sessions.create({ mode:"payment", locale:"pt-BR", customer_email:email, success_url:`${site}/?checkout=success&order=${encodeURIComponent(order.order_number)}`, cancel_url:`${site}/?checkout=cancelled`, expires_at:Math.floor(Date.now()/1000)+30*60, phone_number_collection:{enabled:true}, metadata:{order_id:order.id,order_number:order.order_number}, line_items:[...(lines??[]).map((l:any)=>({quantity:l.quantity,price_data:{currency:"brl",unit_amount:l.unit_price_cents,product_data:{name:`${l.product_name_snapshot} · ${l.size_snapshot}`,metadata:{sku:l.sku_snapshot}}}})),...(order.shipping_cents>0?[{quantity:1,price_data:{currency:"brl",unit_amount:order.shipping_cents,product_data:{name:"Entrega"}}}]:[])] });
    await supabase.rpc("set_order_checkout_session",{p_order_id:order.id,p_session_id:session.id});
    return NextResponse.json({ url:session.url });
  } catch(error) {
    if(orderId) { try { await getSupabaseAdmin().rpc("release_checkout_order",{p_order_id:orderId}); } catch {} }
    const message = error instanceof Error ? error.message : "Checkout indisponível.";
    return NextResponse.json({error:message.includes("sk_test_")||message.includes("SECRET_KEY")?"O checkout de teste ainda precisa ser configurado pelo responsável da loja.":"Não foi possível iniciar o checkout. Revise os dados e tente novamente."},{status:503});
  }
}
