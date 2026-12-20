"use client";

import { useParams } from "next/navigation";
import { InviteForm } from "./invite-form";

export default function InvitePage() {
  const { code } = useParams<{ code: string }>();
  return (
    <InviteForm code={code} />
  );
}
