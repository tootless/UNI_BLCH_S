import { network } from "hardhat";

const { ethers } = await network.connect();

const [seller] = await ethers.getSigners();

const buyerAddress = "0xaCb7661CBB165554997f4CA4B6A07408b08324D5";

const deal = await ethers.deployContract("Deal", [
  buyerAddress,
  0, // BuyerType.B2C
]);

await deal.waitForDeployment();

console.log("Deal deployed at:", await deal.getAddress());
console.log("Seller:", await seller.getAddress());
console.log("Buyer:", buyerAddress);