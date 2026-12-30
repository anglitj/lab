import { Jobs } from "./jobs";

export default function Page() {
  return (
    <main>
      <h1>Job queue demo</h1>
      <p className="intro">
        Each job keeps a CPU core busy for a few seconds. The API only adds it to a queue, and a
        separate worker does the work, so this page stays fast however many jobs you start.
      </p>
      <Jobs />
    </main>
  );
}
