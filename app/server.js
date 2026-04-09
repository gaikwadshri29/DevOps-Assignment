const express = require("express");
const os = require("os");
const client = require("prom-client");
const { Kafka } = require("kafkajs");

const app = express();
const port = process.env.PORT || 8080;
const tenant = process.env.TENANT_NAME || "unknown";
const appVersion = process.env.APP_VERSION || "dev";

const register = new client.Registry();
client.collectDefaultMetrics({ register });
const httpCounter = new client.Counter({
  name: "website_http_requests_total",
  help: "Total HTTP requests",
  labelNames: ["path", "method", "status"]
});
register.registerMetric(httpCounter);

async function publishEvent(eventType, payload) {
  const brokers = process.env.KAFKA_BROKERS;
  if (!brokers) {
    return;
  }

  const kafka = new Kafka({
    clientId: `website-app-${tenant}`,
    brokers: brokers.split(",")
  });

  const producer = kafka.producer();
  try {
    await producer.connect();
    await producer.send({
      topic: process.env.KAFKA_TOPIC || "website-events",
      messages: [
        {
          value: JSON.stringify({
            eventType,
            tenant,
            appVersion,
            timestamp: new Date().toISOString(),
            ...payload
          })
        }
      ]
    });
  } catch (err) {
    console.error("Kafka publish failed:", err.message);
  } finally {
    await producer.disconnect();
  }
}

app.use((req, res, next) => {
  const end = res.end;
  res.end = function (...args) {
    httpCounter.inc({
      path: req.path,
      method: req.method,
      status: String(res.statusCode)
    });
    return end.apply(this, args);
  };
  next();
});

app.get("/", (req, res) => {
  res.json({
    message: "Website deployed successfully",
    tenant,
    appVersion,
    hostname: os.hostname(),
    timestamp: new Date().toISOString()
  });
});

app.get("/healthz", (req, res) => res.status(200).send("ok"));
app.get("/readyz", (req, res) => res.status(200).send("ready"));
app.get("/metrics", async (req, res) => {
  res.set("Content-Type", register.contentType);
  res.end(await register.metrics());
});

app.listen(port, async () => {
  console.log(`website-app listening on port ${port}`);
  await publishEvent("WebsiteCreated", {
    service: "website-app",
    port
  });
});
