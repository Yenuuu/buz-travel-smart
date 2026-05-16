// Purpose: Sends OTP emails through SMTP when email delivery is configured.
const nodemailer = require("nodemailer");

function smtpConfigured() {
  if (process.env.NODE_ENV === "test") return false;

  return Boolean(
    process.env.SMTP_HOST && process.env.SMTP_USER && process.env.SMTP_PASS,
  );
}

function createTransporter() {
  if (!smtpConfigured()) return null;

  return nodemailer.createTransport({
    host: process.env.SMTP_HOST,
    port: Number(process.env.SMTP_PORT || 587),
    secure: process.env.SMTP_SECURE === "true",
    auth: {
      user: process.env.SMTP_USER,
      pass: process.env.SMTP_PASS,
    },
  });
}

async function sendOtpEmail({ to, code, purpose }) {
  const subject =
    purpose === "PASSWORD_RESET"
      ? "BuZ password reset code"
      : "Verify your BuZ email address";
  const intro =
    purpose === "PASSWORD_RESET"
      ? "Use this code to reset your BuZ password."
      : "Use this code to verify your BuZ account.";

  const text = `${intro}\n\nYour code is: ${code}\n\nThis code expires in 10 minutes.`;
  const html = `
    <div style="font-family:Arial,sans-serif;line-height:1.5;color:#111827">
      <h2>${subject}</h2>
      <p>${intro}</p>
      <p style="font-size:28px;font-weight:700;letter-spacing:6px">${code}</p>
      <p>This code expires in 10 minutes.</p>
      <p>If you did not request this, you can ignore this email.</p>
    </div>
  `;

  const transporter = createTransporter();
  if (!transporter) {
    console.log(`[dev email] ${subject} for ${to}: ${code}`);
    return {
      delivered: false,
      devCode: process.env.NODE_ENV === "production" ? undefined : code,
    };
  }

  await transporter.sendMail({
    from: process.env.SMTP_FROM || process.env.SMTP_USER,
    to,
    subject,
    text,
    html,
  });

  return { delivered: true };
}

module.exports = { sendOtpEmail, smtpConfigured };
