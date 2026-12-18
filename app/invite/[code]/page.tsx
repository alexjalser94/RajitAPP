"use client";

import { useParams } from "next/navigation";
import { ThemeToggle } from "../../theme-toggle";
import { InviteForm } from "./invite-form";

export default function InvitePage() {
  const { code } = useParams<{ code: string }>();
  return (
    <>
      <div className="absolute right-3 top-3 z-10">
        <ThemeToggle compact />
      </div>
      <InviteForm code={code} />
    </>
  );
}
