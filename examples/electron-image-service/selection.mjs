export function createSelector(images) {
  let revision = 0;
  return async function select(id) {
    const mine = ++revision;
    let reply;
    try {
      reply = await (id == null ? images.cancel() : images.describe(id));
    } catch {
      reply = { status: 'unavailable' };
    }
    if (mine === revision) return reply;
  };
}
