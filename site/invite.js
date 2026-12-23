// The invite page's logic (tech spec 9.4, TX66): the code from the link,
// and the text to copy. Loaded by index.html, tested by invite.test.mjs.

/** The invite code in [location]: `/i/<code>`, or `?invite=<code>`. */
export function codeFrom(location) {
  const valid = /^[A-Za-z0-9_-]{6,}$/;
  const url = new URL(location);
  const query = url.searchParams.get('invite') ?? url.searchParams.get('token');
  if (query && valid.test(query)) return query;
  const parts = url.pathname.split('/').filter(Boolean);
  if (parts.length === 2 && parts[0] === 'i' && valid.test(parts[1])) return parts[1];
  return null;
}

/** Fills the page: the code card when the link has one. */
export function show(document, location) {
  const code = codeFrom(location);
  const card = document.getElementById('code-card');
  if (!code) {
    card.hidden = true;
    return null;
  }
  card.hidden = false;
  document.getElementById('code').textContent = code;
  const button = document.getElementById('copy');
  button.addEventListener('click', async () => {
    try {
      await navigator.clipboard.writeText(code);
      button.textContent = 'Copied';
    } catch {
      button.textContent = 'Select the code above';
    }
  });
  return code;
}
