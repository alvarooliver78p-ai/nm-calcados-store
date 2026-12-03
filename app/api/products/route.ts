import { NextResponse } from "next/server";
import { getSupabaseServer } from "@/lib/supabase/server";
export const revalidate = 0;
export async function GET() {
  try {
    const db = await getSupabaseServer();
    const { data, error } = await db.from("products").select("id,name,description,badge,image_url,compare_at_cents,categories(name),product_variants(id,size_label,color_name,price_cents,available_quantity)").eq("published", true).order("sort_order");
    if (error) throw error;
    const fallbackImages: Record<string, string[]> = {
      "Tênis": ["https://images.unsplash.com/photo-1794591479586-dc402dcbf89d?auto=format&fit=crop&w=1200&q=85", "https://images.unsplash.com/photo-1778521157912-620fd0d3c6e1?auto=format&fit=crop&w=1200&q=85"],
      "Casual": ["https://images.unsplash.com/photo-1576792741377-eb0f4f6d1a47?auto=format&fit=crop&w=1200&q=85", "https://images.unsplash.com/photo-1777987601447-266e128de448?auto=format&fit=crop&w=1200&q=85"],
      "Sandálias": ["https://images.unsplash.com/photo-1535659513767-f1a7b068ebc1?auto=format&fit=crop&w=1200&q=85", "https://images.unsplash.com/photo-1503758425033-cd7b21496e21?auto=format&fit=crop&w=1200&q=85"],
    };
    const imageIndex = new Map<string, number>();
    const products = (data ?? []).map((p: any) => {
      const variants = p.product_variants ?? [];
      const category = p.categories?.name ?? "Casual";
      const options = fallbackImages[category] ?? fallbackImages.Casual;
      const index = imageIndex.get(category) ?? 0;
      imageIndex.set(category, index + 1);
      return { id:p.id, name:p.name, description:p.description, category, price:(variants[0]?.price_cents ?? 0)/100, oldPrice:p.compare_at_cents ? p.compare_at_cents/100 : undefined, imageUrl:p.image_url || options[index % options.length], color:variants[0]?.color_name ?? "", label:p.badge || "NM Calçados", tone:"bg-[#e7e9cd]", sizes:variants.map((v:any)=>({size:Number(v.size_label),stock:v.available_quantity,variantId:v.id})).filter((v:any)=>Number.isFinite(v.size)), variantIds:variants.map((v:any)=>v.id) };
    });
    return NextResponse.json({ products });
  } catch (error) { return NextResponse.json({ error: error instanceof Error ? error.message : "Não foi possível carregar o catálogo." }, { status: 503 }); }
}
