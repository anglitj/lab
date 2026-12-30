"use client";

import { type FormEvent, useCallback, useEffect, useState } from "react";
import { getJob, type Job, RequestError, startJob } from "./api";

const POLL_MS = 1000;

const LABELS: Record<Job["status"], string> = {
  pending: "Waiting for a worker",
  running: "Running",
  done: "Done",
  failed: "Failed",
};

export function Jobs() {
  const [jobs, setJobs] = useState<Job[]>([]);
  const [seconds, setSeconds] = useState(5);
  const [starting, setStarting] = useState(false);
  const [error, setError] = useState<string>();

  const update = useCallback((job: Job) => {
    setJobs((all) => all.map((other) => (other.id === job.id ? job : other)));
  }, []);

  async function start(event: FormEvent) {
    event.preventDefault();
    setStarting(true);
    setError(undefined);
    try {
      const job = await startJob(seconds);
      setJobs((all) => [job, ...all]);
    } catch (err) {
      setError(err instanceof RequestError ? err.message : "Can't reach the API. Try again.");
    } finally {
      setStarting(false);
    }
  }

  return (
    <>
      <form onSubmit={start}>
        <label htmlFor="seconds">
          Length <output htmlFor="seconds">{seconds} s</output>
        </label>
        <input
          id="seconds"
          type="range"
          min={1}
          max={20}
          value={seconds}
          onChange={(event) => setSeconds(Number(event.target.value))}
        />
        <button type="submit" disabled={starting}>
          {starting ? "Starting…" : "Start job"}
        </button>
      </form>

      {error && <p role="alert">{error}</p>}

      {jobs.length === 0 ? (
        <p className="empty">No jobs yet. Start a few at once to see them queue.</p>
      ) : (
        <ul aria-label="Jobs">
          {jobs.map((job) => (
            <JobRow key={job.id} job={job} onChange={update} />
          ))}
        </ul>
      )}
    </>
  );
}

function JobRow({ job, onChange }: { job: Job; onChange: (job: Job) => void }) {
  const [problem, setProblem] = useState<string>();
  const [gone, setGone] = useState(false);
  const finished = gone || job.status === "done" || job.status === "failed";

  useEffect(() => {
    if (finished) return;
    let stopped = false;
    let timer: ReturnType<typeof setTimeout>;

    // Waits for each answer before asking again, so a slow API isn't flooded.
    async function poll() {
      try {
        const latest = await getJob(job.id);
        if (stopped) return;
        setProblem(undefined);
        onChange(latest);
      } catch (err) {
        if (stopped) return;
        if (err instanceof RequestError) {
          setProblem(err.message);
          setGone(true);
          return;
        }
        setProblem("Can't reach the API. Still trying.");
      }
      timer = setTimeout(poll, POLL_MS);
    }

    timer = setTimeout(poll, POLL_MS);
    return () => {
      stopped = true;
      clearTimeout(timer);
    };
  }, [job.id, finished, onChange]);

  return (
    <li data-status={gone ? "failed" : job.status}>
      <span className="status" role="status">
        {gone ? "Unknown" : LABELS[job.status]}
      </span>
      <span>{job.seconds} s of work</span>
      <code>{job.id.slice(0, 8)}</code>
      {job.attempts > 1 && (
        <span className="note">
          Attempt {job.attempts} of {job.max_attempts}
        </span>
      )}
      {(problem ?? (job.status === "failed" && job.last_error)) && (
        <span className="note">{problem ?? job.last_error}</span>
      )}
    </li>
  );
}
