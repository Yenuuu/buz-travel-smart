// Purpose: Provides a manual driver-flow smoke test script for backend development.
const prisma = require("./src/utils/prisma");
const argon2 = require("argon2");

async function test() {
  const busId = "NB-1234";
  let busDevice = null;

  const isUuid =
    /^[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(
      busId,
    );
  console.log("isUuid:", isUuid);

  if (isUuid) {
    try {
      busDevice = await prisma.busDevice.findUnique({
        where: { busId },
        include: { bus: { include: { route: true } } },
      });
    } catch (e) {
      console.log("UUID lookup failed:", e.message);
    }
  }

  if (!busDevice) {
    console.log("Falling back to plateNumber lookup...");
    const bus = await prisma.bus.findUnique({ where: { plateNumber: busId } });
    if (bus) {
      console.log("Bus found by plate:", bus.id);
      busDevice = await prisma.busDevice.findUnique({
        where: { busId: bus.id },
        include: { bus: { include: { route: true } } },
      });
    }
  }

  if (!busDevice) {
    console.log("No busDevice found.");
    return;
  }

  console.log("BusDevice found:", busDevice.id);
  console.log("Bus Info:", busDevice.bus.plateNumber);
}

test()
  .catch(console.error)
  .finally(() => process.exit(0));
