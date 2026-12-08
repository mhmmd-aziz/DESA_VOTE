import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";
import hre from "hardhat";

const __filename = fileURLToPath(import.meta.url);
const __dirname = path.dirname(__filename);

function upsertEnvVar(lines, key, value) {
  const prefix = `${key}=`;
  let found = false;
  const updated = lines.map((line) => {
    if (line.startsWith(prefix)) {
      found = true;
      return `${key}=${value}`;
    }
    return line;
  });
  if (!found) {
    updated.push(`${key}=${value}`);
  }
  return updated;
}

async function main() {
  console.log("Deploying ElectionAudit contract...");

  const ElectionAudit = await hre.ethers.getContractFactory("ElectionAudit");
  const electionAudit = await ElectionAudit.deploy();
  await electionAudit.waitForDeployment();

  const address = await electionAudit.getAddress();
  console.log(`ElectionAudit deployed to: ${address}`);

  // Sinkronkan konfigurasi ke backend/.env saat deploy ke node localhost.
  if (hre.network.name === "localhost") {
    const envPath = path.resolve(__dirname, "../../backend/.env");
    const examplePath = path.resolve(__dirname, "../../backend/.env.example");

    if (!fs.existsSync(envPath) && fs.existsSync(examplePath)) {
      fs.copyFileSync(examplePath, envPath);
    }

    if (fs.existsSync(envPath)) {
      const defaultHardhatWallet = hre.ethers.HDNodeWallet.fromPhrase(
        "test test test test test test test test test test test junk"
      );
      const raw = fs.readFileSync(envPath, "utf-8");
      let lines = raw.split(/\r?\n/);
      lines = upsertEnvVar(lines, "BLOCKCHAIN_NETWORK", "development");
      lines = upsertEnvVar(lines, "BLOCKCHAIN_RPC_URL", "http://127.0.0.1:8545");
      lines = upsertEnvVar(lines, "BLOCKCHAIN_PRIVATE_KEY", defaultHardhatWallet.privateKey);
      lines = upsertEnvVar(lines, "BLOCKCHAIN_CONTRACT_ADDRESS", address);
      fs.writeFileSync(envPath, lines.join("\n"), "utf-8");
      console.log(`Updated ${envPath} with deployed contract address & localhost RPC.`);
    }
  }
}

main().catch((error) => {
  console.error(error);
  process.exitCode = 1;
});
