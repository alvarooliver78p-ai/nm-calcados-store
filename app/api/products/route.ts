import { NextResponse } from "next/server";
import { getSupabaseServer } from "@/lib/supabase/server";
export const revalidate = 0;
export async function GET() {
  try {
    const db = await getSupabaseServer();
    const { data, error } = await db.from("products").select("id,name,description,badge,image_url,compare_at_cents,categories(name),product_variants(id,size_label,color_name,price_cents,available_quantity)").eq("published", true).order("sort_order");
    if (error) throw error;
    const products = (data ?? []).map((p: any) => {
      const variants = p.product_variants ?? [];
      return { id:p.id, name:p.name, description:p.description, category:p.categories?.name ?? "Casual", price:(variants[0]?.price_cents ?? 0)/100, oldPrice:p.compare_at_cents ? p.compare_at_cents/100 : undefined, imageUrl:p.image_url ?? undefined, color:variants[0]?.color_name ?? "", label:p.badge || "NM Calçados", tone:"bg-[#e7e9cd]", sizes:variants.map((v:any)=>({size:Number(v.size_label),stock:v.available_quantity,variantId:v.id})).filter((v:any)=>Number.isFinite(v.size)), variantIds:variants.map((v:any)=>v.id) };
    });
    return NextResponse.json({ products });
  } catch (error) { return NextResponse.json({ error: error instanceof Error ? error.message : "Não foi possível carregar o catálogo." }, { status: 503 }); }
}
