import { createServerClient } from "@supabase/ssr";
import { NextResponse, type NextRequest } from "next/server";

export async function updateSession(request: NextRequest) {
  let response = NextResponse.next({ request });
  const supabase = createServerClient(
    process.env.NEXT_PUBLIC_SUPABASE_URL!,
    process.env.NEXT_PUBLIC_SUPABASE_ANON_KEY!,
    {
      cookies: {
        getAll: () => request.cookies.getAll(),
        setAll(cookiesToSet) {
          cookiesToSet.forEach(({ name, value }) => request.cookies.set(name, value));
          response = NextResponse.next({ request });
          cookiesToSet.forEach(({ name, value, options }) =>
            response.cookies.set(name, value, options),
          );
        },
      },
    },
  );
  // Refresca el token; no meter codigo entre createServerClient y getUser.
  const {
    data: { user },
  } = await supabase.auth.getUser();

  // Sin sesion -> /login con 307 real (el layout (app) repite la comprobacion y la de perfil).
  const { pathname } = request.nextUrl;
  const isPublic =
    pathname === "/login" ||
    pathname === "/demo" ||
    pathname.startsWith("/invite/") ||
    pathname.startsWith("/api/cron/") || // protegido por Bearer CRON_SECRET en el handler
    pathname === "/sw.js" ||
    pathname === "/manifest.webmanifest";
  if (!user && !isPublic) {
    const url = request.nextUrl.clone();
    url.pathname = "/login";
    url.search = "";
    return NextResponse.redirect(url);
  }
  return response;
}
