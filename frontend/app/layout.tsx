import type { Metadata } from "next";
import "./globals.css";

export const metadata: Metadata = {
  title: "Nova Chat",
  description:
    "LLM chat application — Nova (Mojo) backend with a Next.js frontend",
};

export default function RootLayout({
  children,
}: Readonly<{ children: React.ReactNode }>) {
  return (
    <html lang="zh-CN">
      <body className="min-h-screen bg-surface text-ink antialiased">
        {children}
      </body>
    </html>
  );
}
