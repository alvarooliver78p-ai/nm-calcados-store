import { NextRequest, NextResponse } from "next/server";
import { getSupabaseServer } from "@/lib/supabase/server";
import { getSupabaseAdmin } from "@/lib/supabase/admin";
import { hasExpectedOrigin } from "@/lib/security/origin";

const categories: Record<string, string> = { "Tênis": "tenis", "Casual": "casual", "Sandálias": "sandalias" };

export async function PATCH(req: NextRequest, { params }: { params: Promise<{ id: string }> }) {
  try {
    if (!hasExpectedOrigin(req)) return NextResponse.json({ error: "Origem não permitida." }, { status: 403 });
    const session = await getSupabaseServer();
    const { data: { user } } = await session.auth.getUser();
    if (!user || user.app_metadata?.store_role !== "admin") return NextResponse.json({ error: "Acesso restrito." }, { status: 403 });

    const { id } = await params;
    const body = await req.json();
    const name = String(body.name ?? "").trim();
    const description = String(body.description ?? "").trim();
    const category = String(body.category ?? "");
    const price = Math.round(Number(body.price) * 100);
    const compareAt = body.compareAt ? Math.round(Number(body.compareAt) * 100) : null;
    const imageUrl = String(body.imageUrl ?? "").trim();
    const storagePrefix = `${process.env.NEXT_PUBLIC_SUPABASE_URL}/storage/v1/object/public/product-images/`;
    if (!/^[0-9a-f-]{36}$/i.test(id) || name.length < 2 || name.length > 100 || description.length > 2500 || !categories[category] || !Number.isInteger(price) || price < 1 || price > 10000000 || (compareAt !== null && (!Number.isInteger(compareAt) || compareAt <= price || compareAt > 100000000)) || (imageUrl && !imageUrl.startsWith(storagePrefix))) {
      return NextResponse.json({ error: "Confira os dados do produto, do desconto e da foto." }, { status: 400 });
    }

    const db = getSupabaseAdmin();
    const { data: cat, error: catError } = await db.from("categories").select("id").eq("slug", categories[category]).single();
    if (catError || !cat) return NextResponse.json({ error: "Categoria indisponível." }, { status: 400 });
    const { error } = await db.from("products").update({ name, description, category_id: cat.id, image_url: imageUrl || null, compare_at_cents: compareAt, updated_at: new Date().toISOString() }).eq("id", id);
    if (error) throw error;
    const { error: priceError } = await db.from("product_variants").update({ price_cents: price }).eq("product_id", id);
    if (priceError) throw priceError;
    return NextResponse.json({ ok: true });
  } catch {
    return NextResponse.json({ error: "Não foi possível atualizar o produto." }, { status: 503 });
  }
}
