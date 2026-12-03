import type { Metadata } from "next";
import "./globals.css";
export const metadata: Metadata = { title: "NM Calçados — feito para ir mais longe", description: "Calçados pensados para a vida real." };
export default function RootLayout({ children }: Readonly<{ children: React.ReactNode }>) { return <html lang="pt-BR"><body>{children}</body></html>; }
