import Link from "next/link";
import { Brand } from "../ui";
import { ThemeToggle } from "../theme-toggle";
import { LoginScene } from "../login-scene";
import { LoginForm } from "./form";

export default function LoginPage() {
  return (
    <main className="flex flex-1 flex-col">
      <LoginScene />
      <div className="flex flex-1 flex-col justify-center gap-6 p-6">
        <h1 className="flex flex-col items-center gap-3 text-center">
          <Brand size={64} className="flex-col" />
        </h1>
        <LoginForm />
        <p className="text-center text-sm text-muted">¿Sin cuenta? Pide una invitación al admin.</p>
        <Link href="/demo" className="btn-ghost">Probar la demo</Link>
        <ThemeToggle />
      </div>
    </main>
  );
}
