import { cronResponse } from "@/lib/sync-calendar";

export const maxDuration = 30;

export const GET = (req: Request) => cronResponse(req, false);
