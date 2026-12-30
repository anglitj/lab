// Calls to the backend. The addresses are relative: the load balancer that served this page also
// sends /api to the backend.

export interface Job {
  id: string;
  status: "pending" | "running" | "done" | "failed";
  seconds: number;
  attempts: number;
  max_attempts: number;
  last_error: string | null;
}

/** The backend answered, and trying the same request again won't help. */
export class RequestError extends Error {}

async function request(path: string, init?: RequestInit): Promise<Job> {
  const response = await fetch(path, { ...init, signal: AbortSignal.timeout(5000) });
  if (response.ok) return response.json();
  if (response.status === 404) throw new RequestError("This job no longer exists.");
  if (response.status < 500) throw new RequestError("The API rejected this request.");
  throw new Error(`The API answered with status ${response.status}`);
}

export function startJob(seconds: number): Promise<Job> {
  return request("/api/jobs", {
    method: "POST",
    headers: { "content-type": "application/json" },
    body: JSON.stringify({ seconds }),
  });
}

export function getJob(id: string): Promise<Job> {
  return request(`/api/jobs/${id}`);
}
