/**
 * BuZ Travel Smart — Database Seed Script
 *
 * Seeds:
 *  - Route 100 (Pettah → Moratuwa), 7 stops, all fares
 *  - Route 101 (Colombo Fort → Moratuwa), 8 stops, all fares
 *  - 1 BUS_OWNER user (demo owner)
 *  - 2 APPROVED buses (one AC with seat plan, one NON_AC)
 *  - 2 BusDevices (Argon2-hashed passwords)
 *  - 2 APPROVED drivers (Argon2-hashed PINs)
 *  - 2 BusDriverAssignments
 *  - 1 ADMIN user
 *
 * Run: node prisma/seed.js
 */

const { PrismaClient } = require('../generated/prisma');
const argon2 = require('argon2');

const prisma = new PrismaClient();

// ──────────────────────────────────────────────────────────────────────────────
// DATA DEFINITIONS
// ──────────────────────────────────────────────────────────────────────────────

const route100Stops = [
  { sequence: 1, name: 'Pettah',        latitude: 6.9385, longitude: 79.8497 },
  { sequence: 2, name: 'Slave Island',  latitude: 6.9178, longitude: 79.8490 },
  { sequence: 3, name: 'Bambalapitiya', latitude: 6.8924, longitude: 79.8558 },
  { sequence: 4, name: 'Wellawatte',    latitude: 6.8724, longitude: 79.8600 },
  { sequence: 5, name: 'Dehiwala',      latitude: 6.8511, longitude: 79.8650 },
  { sequence: 6, name: 'Mount Lavinia', latitude: 6.8385, longitude: 79.8651 },
  { sequence: 7, name: 'Moratuwa',      latitude: 6.7971, longitude: 79.8817 },
];

const route101Stops = [
  { sequence: 1, name: 'Colombo Fort',  latitude: 6.9344, longitude: 79.8428 },
  { sequence: 2, name: 'Pettah',        latitude: 6.9385, longitude: 79.8497 },
  { sequence: 3, name: 'Slave Island',  latitude: 6.9178, longitude: 79.8490 },
  { sequence: 4, name: 'Bambalapitiya', latitude: 6.8924, longitude: 79.8558 },
  { sequence: 5, name: 'Wellawatte',    latitude: 6.8724, longitude: 79.8600 },
  { sequence: 6, name: 'Dehiwala',      latitude: 6.8511, longitude: 79.8650 },
  { sequence: 7, name: 'Mount Lavinia', latitude: 6.8385, longitude: 79.8651 },
  { sequence: 8, name: 'Moratuwa',      latitude: 6.7971, longitude: 79.8817 },
];

const route102Stops = [...route101Stops]
  .reverse()
  .map((stop, index) => ({ ...stop, sequence: index + 1 }));

// Generate all stop-pair fares where fromStop.sequence < toStop.sequence
function generateFares(stops) {
  const fares = [];
  for (let i = 0; i < stops.length; i++) {
    for (let j = i + 1; j < stops.length; j++) {
      const sections = stops[j].sequence - stops[i].sequence;
      fares.push({
        fromIdx: i,
        toIdx: j,
        basePrice: sections * 12,
        acSurcharge: sections * 5,
      });
    }
  }
  return fares;
}

// Generate 4-column × 10-row seat plan
function generateSeatPlan() {
  const rows = 10;
  const cols = ['A', 'B', 'C', 'D'];
  const plan = [];
  for (let r = 1; r <= rows; r++) {
    plan.push(cols.map((c) => `${r}${c}`));
  }
  return JSON.stringify(plan);
}

// ──────────────────────────────────────────────────────────────────────────────
// MAIN SEED
// ──────────────────────────────────────────────────────────────────────────────
async function main() {
  console.log('🌱 Starting seed...\n');

  // ── 1. Admin user ────────────────────────────────────────────────────────────
  console.log('Creating admin user...');
  const adminPasswordHash = await argon2.hash('admin123');
  const admin = await prisma.user.upsert({
    where: { email: 'admin@buz.lk' },
    update: {},
    create: {
      name: 'Admin',
      email: 'admin@buz.lk',
      phone: '0700000000',
      passwordHash: adminPasswordHash,
      role: 'ADMIN',
    },
  });
  console.log(`  ✓ Admin: ${admin.email}`);

  // ── 2. Demo BUS_OWNER user ───────────────────────────────────────────────────
  console.log('Creating demo bus owner...');
  const ownerPasswordHash = await argon2.hash('owner123');
  const owner = await prisma.user.upsert({
    where: { email: 'owner@buz.lk' },
    update: {},
    create: {
      name: 'Demo Owner',
      email: 'owner@buz.lk',
      phone: '0711234567',
      passwordHash: ownerPasswordHash,
      role: 'BUS_OWNER',
    },
  });
  console.log(`  ✓ Owner: ${owner.email}`);

  // ── 2b. Dummy PASSENGER user ──────────────────────────────────────────────────
  console.log('Creating demo passenger...');
  const passengerPasswordHash = await argon2.hash('pass1234');
  const passenger = await prisma.user.upsert({
    where: { email: 'passenger@buz.lk' },
    update: {},
    create: {
      name: 'John Doe',
      email: 'passenger@buz.lk',
      phone: '0777123456',
      passwordHash: passengerPasswordHash,
      role: 'PASSENGER',
    },
  });
  console.log(`  ✓ Passenger: ${passenger.email}`);

  // ── 3. Route 100 ─────────────────────────────────────────────────────────────
  console.log('\nCreating Route 100...');
  const route100 = await prisma.route.upsert({
    where: { routeNumber: '100' },
    update: {
      name: 'Pettah to Moratuwa',
      description: 'Coastal corridor from Pettah to Moratuwa',
    },
    create: {
      routeNumber: '100',
      name: 'Pettah to Moratuwa',
      description: 'Coastal corridor from Pettah to Moratuwa',
    },
  });
  console.log(`  ✓ Route 100: ${route100.name}`);

  // Stops for Route 100
  const stops100 = [];
  for (const s of route100Stops) {
    const stop = await prisma.stop.create({
      data: { routeId: route100.id, ...s },
    });
    stops100.push(stop);
  }
  console.log(`  ✓ ${stops100.length} stops created`);

  // Fares for Route 100
  const fares100 = generateFares(stops100);
  for (const f of fares100) {
    await prisma.fare.create({
      data: {
        routeId: route100.id,
        fromStopId: stops100[f.fromIdx].id,
        toStopId: stops100[f.toIdx].id,
        basePrice: f.basePrice,
        acSurcharge: f.acSurcharge,
      },
    });
  }
  console.log(`  ✓ ${fares100.length} fares created`);

  // ── 4. Route 101 ─────────────────────────────────────────────────────────────
  console.log('\nCreating Route 101...');
  const route101 = await prisma.route.upsert({
    where: { routeNumber: '101' },
    update: {},
    create: {
      routeNumber: '101',
      name: 'Colombo Fort to Moratuwa',
      description: 'Coastal route via Dehiwala and Mount Lavinia',
    },
  });
  console.log(`  ✓ Route 101: ${route101.name}`);

  // Stops for Route 101
  const stops101 = [];
  for (const s of route101Stops) {
    const stop = await prisma.stop.create({
      data: { routeId: route101.id, ...s },
    });
    stops101.push(stop);
  }
  console.log(`  ✓ ${stops101.length} stops created`);

  // Fares for Route 101
  const fares101 = generateFares(stops101);
  for (const f of fares101) {
    await prisma.fare.create({
      data: {
        routeId: route101.id,
        fromStopId: stops101[f.fromIdx].id,
        toStopId: stops101[f.toIdx].id,
        basePrice: f.basePrice,
        acSurcharge: f.acSurcharge,
      },
    });
  }
  console.log(`  ✓ ${fares101.length} fares created`);

  // ── 5. Buses ──────────────────────────────────────────────────────────────────
  console.log('\nCreating Route 102...');
  const route102 = await prisma.route.upsert({
    where: { routeNumber: '102' },
    update: {},
    create: {
      routeNumber: '102',
      name: 'Moratuwa to Colombo Fort',
      description: 'Reverse coastal route via Mount Lavinia and Dehiwala',
    },
  });
  console.log(`  âœ“ Route 102: ${route102.name}`);

  const stops102 = [];
  for (const s of route102Stops) {
    const stop = await prisma.stop.create({
      data: { routeId: route102.id, ...s },
    });
    stops102.push(stop);
  }
  console.log(`  âœ“ ${stops102.length} stops created`);

  const fares102 = generateFares(stops102);
  for (const f of fares102) {
    await prisma.fare.create({
      data: {
        routeId: route102.id,
        fromStopId: stops102[f.fromIdx].id,
        toStopId: stops102[f.toIdx].id,
        basePrice: f.basePrice,
        acSurcharge: f.acSurcharge,
      },
    });
  }
  console.log(`  âœ“ ${fares102.length} fares created`);

  console.log('\nCreating buses...');
  const busA = await prisma.bus.create({
    data: {
      busOwnerId: owner.id,
      plateNumber: 'NB-1234',
      type: 'AC',
      routeId: route100.id,
      seatBookingEnabled: true,
      seatPlanJson: generateSeatPlan(),
      timeSlots: JSON.stringify(['06:00', '09:00', '14:00', '18:00']),
      status: 'APPROVED',
    },
  });
  console.log(`  ✓ Bus A (AC): ${busA.plateNumber}`);

  const busB = await prisma.bus.create({
    data: {
      busOwnerId: owner.id,
      plateNumber: 'NB-5678',
      type: 'NON_AC',
      routeId: route101.id,
      seatBookingEnabled: false,
      status: 'APPROVED',
    },
  });
  console.log(`  ✓ Bus B (NON_AC): ${busB.plateNumber}`);

  // ── 6. Bus Devices ───────────────────────────────────────────────────────────
  const busC = await prisma.bus.create({
    data: {
      busOwnerId: owner.id,
      plateNumber: 'NB-9012',
      type: 'NON_AC',
      routeId: route102.id,
      seatBookingEnabled: false,
      timeSlots: JSON.stringify(['07:00', '10:30', '15:30', '19:30']),
      status: 'APPROVED',
    },
  });
  console.log(`  âœ“ Bus C (NON_AC): ${busC.plateNumber}`);

  console.log('\nCreating bus devices...');
  await prisma.busDevice.create({
    data: {
      busId: busA.id,
      passwordHash: await argon2.hash('bus123'),
    },
  });
  await prisma.busDevice.create({
    data: {
      busId: busB.id,
      passwordHash: await argon2.hash('bus456'),
    },
  });
  console.log('  ✓ Bus A device (password: bus123)');
  console.log('  ✓ Bus B device (password: bus456)');

  // ── 7. Drivers ───────────────────────────────────────────────────────────────
  await prisma.busDevice.create({
    data: {
      busId: busC.id,
      passwordHash: await argon2.hash('bus789'),
    },
  });
  console.log('  âœ“ Bus C device (password: bus789)');

  console.log('\nCreating drivers...');
  const driverA = await prisma.driver.create({
    data: {
      busOwnerId: owner.id,
      name: 'Kamal Perera',
      nicNumber: '199012345678',
      nicImageUrl: 'https://placeholder.buz.lk/nic/kamal.jpg',
      licenseImageUrl: 'https://placeholder.buz.lk/license/kamal.jpg',
      pinHash: await argon2.hash('1234'),
      status: 'APPROVED',
    },
  });
  console.log(`  ✓ Driver A: ${driverA.name}`);

  const driverB = await prisma.driver.create({
    data: {
      busOwnerId: owner.id,
      name: 'Suresh Silva',
      nicNumber: '198512367890',
      nicImageUrl: 'https://placeholder.buz.lk/nic/suresh.jpg',
      licenseImageUrl: 'https://placeholder.buz.lk/license/suresh.jpg',
      pinHash: await argon2.hash('5678'),
      status: 'APPROVED',
    },
  });
  console.log(`  ✓ Driver B: ${driverB.name}`);

  // ── 8. Driver Assignments ────────────────────────────────────────────────────
  const driverC = await prisma.driver.create({
    data: {
      busOwnerId: owner.id,
      name: 'Nimal Fernando',
      nicNumber: '199412349876',
      nicImageUrl: 'https://placeholder.buz.lk/nic/nimal.jpg',
      licenseImageUrl: 'https://placeholder.buz.lk/license/nimal.jpg',
      pinHash: await argon2.hash('9012'),
      status: 'APPROVED',
    },
  });
  console.log(`  âœ“ Driver C: ${driverC.name}`);

  console.log('\nCreating bus-driver assignments...');
  await prisma.busDriverAssignment.create({
    data: { busId: busA.id, driverId: driverA.id },
  });
  await prisma.busDriverAssignment.create({
    data: { busId: busB.id, driverId: driverB.id },
  });
  await prisma.busDriverAssignment.create({
    data: { busId: busC.id, driverId: driverC.id },
  });
  console.log('  ✓ Kamal Perera → Bus NB-1234 (Route 100)');
  console.log('  ✓ Suresh Silva → Bus NB-5678 (Route 101)');
  console.log('  Nimal Fernando -> Bus NB-9012 (Route 102)');

  console.log('\n✅ Seed complete!');
  console.log('  Admin:      admin@buz.lk / admin123');
  console.log('  Bus Owner:  owner@buz.lk / owner123');
  console.log('  Passenger:  passenger@buz.lk / pass1234');
  console.log('  Bus A device password: bus123');
  console.log('  Bus B device password: bus456');
  console.log('  Bus C device password: bus789');
  console.log('  Driver Kamal PIN: 1234');
  console.log('  Driver Suresh PIN: 5678');
  console.log('  Driver Nimal PIN: 9012');
}

main()
  .catch((err) => {
    console.error('\n❌ Seed failed:', err);
    process.exit(1);
  })
  .finally(async () => {
    await prisma.$disconnect();
  });
