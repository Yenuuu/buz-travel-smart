// Purpose: Decides whether an active trip is recent enough to be shown as live.
const prisma = require("./prisma");

const ACTIVE_TRIP_GRACE_MS = 12 * 60 * 60 * 1000;

function activeTripCutoff() {
  return new Date(Date.now() - ACTIVE_TRIP_GRACE_MS);
}

function freshActiveTripWhere(extra = {}) {
  const cutoff = activeTripCutoff();
  return {
    ...extra,
    isActive: true,
    OR: [
      { lastLocationAt: { gte: cutoff } },
      { lastLocationAt: null, startedAt: { gte: cutoff } },
    ],
  };
}

async function deactivateStaleTrips() {
  const cutoff = activeTripCutoff();
  await prisma.tripSession.updateMany({
    where: {
      isActive: true,
      OR: [
        { lastLocationAt: { lt: cutoff } },
        { lastLocationAt: null, startedAt: { lt: cutoff } },
      ],
    },
    data: { isActive: false, endedAt: new Date() },
  });
}

module.exports = {
  ACTIVE_TRIP_GRACE_MS,
  activeTripCutoff,
  freshActiveTripWhere,
  deactivateStaleTrips,
};
