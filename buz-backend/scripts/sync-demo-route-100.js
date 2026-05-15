// Purpose: Synchronizes demo route 100 data used for local testing and presentations.
const { PrismaClient } = require("../generated/prisma");

const prisma = new PrismaClient();

const route100Stops = [
  { sequence: 1, name: "Pettah", latitude: 6.9385, longitude: 79.8497 },
  { sequence: 2, name: "Slave Island", latitude: 6.9178, longitude: 79.849 },
  { sequence: 3, name: "Bambalapitiya", latitude: 6.8924, longitude: 79.8558 },
  { sequence: 4, name: "Wellawatte", latitude: 6.8724, longitude: 79.86 },
  { sequence: 5, name: "Dehiwala", latitude: 6.8511, longitude: 79.865 },
  { sequence: 6, name: "Mount Lavinia", latitude: 6.8385, longitude: 79.8651 },
  { sequence: 7, name: "Moratuwa", latitude: 6.7971, longitude: 79.8817 },
];

function generateFares(stops) {
  const fares = [];
  for (let i = 0; i < stops.length; i += 1) {
    for (let j = i + 1; j < stops.length; j += 1) {
      const sections = stops[j].sequence - stops[i].sequence;
      fares.push({
        fromStopId: stops[i].id,
        toStopId: stops[j].id,
        basePrice: sections * 12,
        acSurcharge: sections * 5,
      });
    }
  }
  return fares;
}

async function main() {
  const route = await prisma.route.upsert({
    where: { routeNumber: "100" },
    update: {
      name: "Pettah to Moratuwa",
      description: "Coastal corridor from Pettah to Moratuwa",
    },
    create: {
      routeNumber: "100",
      name: "Pettah to Moratuwa",
      description: "Coastal corridor from Pettah to Moratuwa",
    },
  });

  await prisma.fare.deleteMany({ where: { routeId: route.id } });

  const savedStops = [];
  for (const stopData of route100Stops) {
    const existing = await prisma.stop.findFirst({
      where: { routeId: route.id, sequence: stopData.sequence },
    });

    const stop = existing
      ? await prisma.stop.update({
          where: { id: existing.id },
          data: stopData,
        })
      : await prisma.stop.create({
          data: { routeId: route.id, ...stopData },
        });

    savedStops.push(stop);
  }

  try {
    await prisma.stop.deleteMany({
      where: {
        routeId: route.id,
        sequence: { gt: route100Stops.length },
      },
    });
  } catch (error) {
    console.warn(
      "Could not delete old Route 100 stops because existing records reference them.",
    );
  }

  for (const fare of generateFares(savedStops)) {
    await prisma.fare.create({
      data: {
        routeId: route.id,
        ...fare,
      },
    });
  }

  console.log("Route 100 synced to Pettah to Moratuwa.");
}

main()
  .catch((error) => {
    console.error(error);
    process.exit(1);
  })
  .finally(async () => {
    await prisma.$disconnect();
  });
