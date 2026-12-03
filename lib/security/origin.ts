export function hasExpectedOrigin(request: Request) {
  const origin = request.headers.get("origin");
  if (!origin) return false;
  try {
    const expected = process.env.NEXT_PUBLIC_SITE_URL?.trim() || request.url;
    return new URL(origin).origin === new URL(expected).origin;
  } catch {
    return false;
  }
}
