import { NextResponse } from "next/server";
import { getSupabaseServer } from "@/lib/supabase/server";
export async function GET() {
  try { const db=await getSupabaseServer(); const {data:{user}}=await db.auth.getUser(); if(!user)return NextResponse.json({error:"Entre na sua conta para ver pedidos."},{status:401}); const {data,error}=await db.from("orders").select("id,order_number,status,payment_status,total_cents,created_at,order_items(product_name_snapshot,size_snapshot,quantity)").order("created_at",{ascending:false}); if(error)throw error; return NextResponse.json({orders:data??[]}); }
  catch { return NextResponse.json({error:"Não foi possível carregar os pedidos."},{status:503}); }
}
