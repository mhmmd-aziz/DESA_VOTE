import hre from "hardhat";

async function main() {
  console.log("Deploying ElectionAudit contract...");

  const ElectionAudit = await hre.ethers.getContractFactory("ElectionAudit");
  const electionAudit = await ElectionAudit.deploy();

  await electionAudit.waitForDeployment();

  const address = await electionAudit.getAddress();
  console.log(`ElectionAudit deployed to: ${address}`);
}

main().catch((error) => {
  console.error(error);
  process.exitCode = 1;
});
