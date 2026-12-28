import { cronResponse } from "@/lib/sync-calendar";

export const maxDuration = 60;

export const GET = (req: Request) => cronResponse(req, false);
