// Purpose: Exports the shared Prisma client used by backend routes.
const { PrismaClient } = require("../../generated/prisma");

const prisma = new PrismaClient({});

module.exports = prisma;
