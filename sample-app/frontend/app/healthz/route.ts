// For load balancers and container health checks. It doesn't call the backend: a backend outage
// must not take the frontend down too.
export const dynamic = "force-static";

export function GET() {
  return Response.json({ status: "ok" });
}
