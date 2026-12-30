import type { NextConfig } from "next";

const config: NextConfig = {
  output: "standalone", // a small server with only the packages it uses, for the container image
  poweredByHeader: false,

  // For "npm run dev" only. Everywhere else a load balancer sends /api to the backend, so the
  // built image contains no backend address and runs unchanged in any environment.
  async rewrites() {
    if (process.env.NODE_ENV !== "development") return [];
    return [{ source: "/api/:path*", destination: "http://localhost:4000/api/:path*" }];
  },
};

export default config;
