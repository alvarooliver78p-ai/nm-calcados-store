import "server-only";
import Stripe from "stripe";
export function getStripeTestClient() {
  const key = process.env.STRIPE_SECRET_KEY;
  if (!key || !key.startsWith("sk_test_")) throw new Error("Configure uma chave Stripe de teste (sk_test_). Pagamentos reais estão desabilitados.");
  return new Stripe(key);
}
