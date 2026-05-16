// Purpose: Tests registration, email verification, and password reset OTP flows end to end.
process.env.NODE_ENV = "test";

const assert = require("node:assert/strict");
const test = require("node:test");

const prisma = require("../../src/utils/prisma");
const { server } = require("../../server");

let baseUrl;
let prefix;
const createdEmails = [];

async function request(path, options = {}) {
  const response = await fetch(`${baseUrl}${path}`, {
    ...options,
    headers: {
      "content-type": "application/json",
      ...(options.headers || {}),
    },
  });
  const text = await response.text();
  const data = text ? JSON.parse(text) : null;
  return { response, data };
}

async function expectJson(path, options = {}) {
  const { response, data } = await request(path, options);
  if (!response.ok) {
    throw new Error(`${path} ${response.status}: ${JSON.stringify(data)}`);
  }
  return data;
}

test.before(async () => {
  await new Promise((resolve) => {
    server.listen(0, "127.0.0.1", resolve);
  });
  const address = server.address();
  baseUrl = `http://${address.address}:${address.port}`;
  prefix = `auth${Date.now()}`;
});

test.after(async () => {
  await prisma.otpCode.deleteMany({ where: { email: { in: createdEmails } } });
  await prisma.user.deleteMany({ where: { email: { in: createdEmails } } });
  await prisma.$disconnect();
  await new Promise((resolve) => server.close(resolve));
});

test("registration requires email verification before login", async () => {
  const email = `${prefix}-passenger@buz.test`;
  createdEmails.push(email);

  const registered = await expectJson("/api/auth/register", {
    method: "POST",
    body: JSON.stringify({
      name: "OTP Passenger",
      email,
      phone: "0700000100",
      password: "pass1234",
      role: "PASSENGER",
    }),
  });

  assert.equal(registered.emailVerificationRequired, true);
  assert.equal(registered.user.emailVerified, false);
  assert.match(registered.devOtp, /^\d{6}$/);

  const resent = await expectJson("/api/auth/register", {
    method: "POST",
    body: JSON.stringify({
      name: "OTP Passenger Updated",
      email,
      phone: "0700000199",
      password: "pass1234",
      role: "PASSENGER",
    }),
  });
  assert.equal(resent.emailVerificationRequired, true);
  assert.equal(resent.user.emailVerified, false);
  assert.equal(resent.devOtp, undefined);
  assert.match(resent.message, /already sent/i);

  const blockedLogin = await request("/api/auth/login", {
    method: "POST",
    body: JSON.stringify({ email, password: "pass1234" }),
  });
  assert.equal(blockedLogin.response.status, 403);
  assert.equal(blockedLogin.data.emailVerificationRequired, true);
  assert.equal(blockedLogin.data.devOtp, undefined);

  const verified = await expectJson("/api/auth/verify-email", {
    method: "POST",
    body: JSON.stringify({ email, otp: registered.devOtp }),
  });
  assert.ok(verified.token);
  assert.equal(verified.user.emailVerified, true);

  const login = await expectJson("/api/auth/login", {
    method: "POST",
    body: JSON.stringify({ email, password: "pass1234" }),
  });
  assert.ok(login.token);

  const duplicate = await request("/api/auth/register", {
    method: "POST",
    body: JSON.stringify({
      name: "Duplicate Passenger",
      email,
      phone: "0700000102",
      password: "pass1234",
      role: "PASSENGER",
    }),
  });
  assert.equal(duplicate.response.status, 409);
  assert.equal(duplicate.data.error, "Email is already registered");
});

test("forgot password OTP resets local passenger password", async () => {
  const email = `${prefix}-reset@buz.test`;
  createdEmails.push(email);

  const registered = await expectJson("/api/auth/register", {
    method: "POST",
    body: JSON.stringify({
      name: "Reset Passenger",
      email,
      phone: "0700000101",
      password: "oldpass123",
      role: "PASSENGER",
    }),
  });
  await expectJson("/api/auth/verify-email", {
    method: "POST",
    body: JSON.stringify({ email, otp: registered.devOtp }),
  });

  const reset = await expectJson("/api/auth/forgot-password", {
    method: "POST",
    body: JSON.stringify({ email }),
  });
  assert.match(reset.devOtp, /^\d{6}$/);

  await expectJson("/api/auth/reset-password", {
    method: "POST",
    body: JSON.stringify({
      email,
      otp: reset.devOtp,
      password: "newpass123",
    }),
  });

  const oldLogin = await request("/api/auth/login", {
    method: "POST",
    body: JSON.stringify({ email, password: "oldpass123" }),
  });
  assert.equal(oldLogin.response.status, 401);

  const newLogin = await expectJson("/api/auth/login", {
    method: "POST",
    body: JSON.stringify({ email, password: "newpass123" }),
  });
  assert.ok(newLogin.token);
});
