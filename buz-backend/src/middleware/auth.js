// Purpose: Verifies JWT tokens and checks role permissions for protected backend routes.
const { verifyToken } = require("../utils/jwt");

/**
 * Middleware: verifyToken
 * Reads "Authorization: Bearer <token>", verifies it, and attaches
 * the decoded payload to req.user.
 */
function verifyTokenMiddleware(req, res, next) {
  const authHeader = req.headers["authorization"];

  if (!authHeader || !authHeader.startsWith("Bearer ")) {
    return res.status(401).json({ error: "Unauthorized: missing token" });
  }

  const token = authHeader.split(" ")[1];

  try {
    const decoded = verifyToken(token);
    req.user = decoded; // { userId, role, iat, exp }
    next();
  } catch (err) {
    return res
      .status(401)
      .json({ error: "Unauthorized: invalid or expired token" });
  }
}

/**
 * Middleware factory: requireRole(...roles)
 * Must be used after verifyToken.
 * Returns 403 if req.user.role is not one of the allowed roles.
 *
 * Usage: router.get('/admin-only', verifyToken, requireRole('ADMIN'), handler)
 */
function requireRole(...roles) {
  return (req, res, next) => {
    if (!req.user || !roles.includes(req.user.role)) {
      return res
        .status(403)
        .json({ error: "Forbidden: insufficient permissions" });
    }
    next();
  };
}

module.exports = { verifyToken: verifyTokenMiddleware, requireRole };
