// Purpose: Seeds a demo passenger account for local login and booking tests.
/**
 * BuZ Travel Smart — Single Passenger Seed Script
 */
const { PrismaClient } = require("../generated/prisma");
const argon2 = require("argon2");

const prisma = new PrismaClient();

async function main() {
  console.log("🌱 Seeding dummy passenger...");

  const passwordHash = await argon2.hash("pass1234");

  const user = await prisma.user.upsert({
    where: { email: "passenger@buz.lk" },
    update: {},
    create: {
      name: "John Doe",
      email: "passenger@buz.lk",
      phone: "0777123456",
      passwordHash: passwordHash,
      role: "PASSENGER",
    },
  });

  console.log(`✅ Success: ${user.name} (${user.email}) created/updated.`);
  console.log("Credentials: passenger@buz.lk / pass1234");
}

main()
  .catch((err) => {
    console.error("\n❌ Seed failed:", err);
    process.exit(1);
  })
  .finally(async () => {
    await prisma.$disconnect();
  });
