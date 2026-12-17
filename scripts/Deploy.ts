import { network } from "hardhat";

const { ethers } = await network.create();

const [seller, buyer] = await ethers.getSigners();

const deal = await ethers.deployContract("Deal", [
  await buyer.getAddress(),
  0, // BuyerType.B2C
]);

await deal.waitForDeployment();

console.log("Deal deployed at:", await deal.getAddress());
console.log("Seller:", await seller.getAddress());
console.log("Buyer:", await buyer.getAddress());