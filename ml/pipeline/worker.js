export default {
  async fetch(request, env) {
    const url = new URL(request.url);
    if (!url.pathname.startsWith('/v2/directions/foot-walking')) {
      return new Response('no', { status: 404 });
    }
    return fetch('https://api.openrouteservice.org' + url.pathname, {
      method: 'POST',
      headers: { Authorization: env.ORS_KEY, 'Content-Type': 'application/json' },
      body: await request.text(),
    });
  },
};
