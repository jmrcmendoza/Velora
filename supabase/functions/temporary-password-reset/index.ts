// Retained as a tombstone so deploying this directory disables older unsafe releases.
Deno.serve((req: Request) => new Response(
  req.method === "OPTIONS" ? "ok" : JSON.stringify({ error: "Direct password reset has been retired. Request a verified recovery email in Velora." }),
  {
    status: req.method === "OPTIONS" ? 200 : 410,
    headers: {
      "Access-Control-Allow-Origin": "*",
      "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
      "Content-Type": "application/json",
    },
  },
));
