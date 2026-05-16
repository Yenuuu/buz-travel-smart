// Purpose: Provides a small manual API smoke test script for backend development.
const http = require("http");

const data = JSON.stringify({
  busId: "NB-1234",
  password: "bus123",
});

const options = {
  hostname: "localhost",
  port: 3000,
  path: "/api/driver/bus-login",
  method: "POST",
  headers: {
    "Content-Type": "application/json",
    "Content-Length": data.length,
  },
};

const req = http.request(options, (res) => {
  console.log(`Status: ${res.statusCode}`);
  res.on("data", (d) => {
    process.stdout.write(d);
  });
});

req.on("error", (error) => {
  console.error(error);
});

req.write(data);
req.end();
