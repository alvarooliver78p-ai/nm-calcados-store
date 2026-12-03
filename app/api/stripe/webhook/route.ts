import { NextRequest, NextResponse } from "next/server";
import { getSupabaseAdmin } from "@/lib/supabase/admin";
import { getStripeTestClient } from "@/lib/stripe";
export const runtime = "nodejs";
export async function POST(req: NextRequest) {
  const signature=req.headers.get("stripe-signature"); const secret=process.env.STRIPE_WEBHOOK_SECRET;
  if(!signature||!secret) return NextResponse.json({error:"Webhook não configurado"},{status:400});
  try {
    const stripe=getStripeTestClient(); const event=stripe.webhooks.constructEvent(await req.text(),signature,secret);
    const session=event.data.object as import("stripe").Stripe.Checkout.Session;
    if(["checkout.session.completed","checkout.session.async_payment_succeeded","checkout.session.async_payment_failed","checkout.session.expired"].includes(event.type)) {
      const paymentStatus=event.type.endsWith("expired")?"expired":event.type.endsWith("failed")?"failed":session.payment_status==="paid"?"paid":"pending";
      const {error}=await getSupabaseAdmin().rpc("process_checkout_event",{p_event_id:event.id,p_event_type:event.type,p_session_id:session.id,p_payment_status:paymentStatus,p_payment_intent_id:typeof session.payment_intent==="string"?session.payment_intent:null});
      if(error) throw error;
    }
    return NextResponse.json({received:true});
  } catch { return NextResponse.json({error:"Assinatura ou processamento do webhook inválido."},{status:400}); }
}
