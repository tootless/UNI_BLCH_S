import test from 'node:test';
import assert from 'node:assert/strict';
import hre from 'hardhat';

test('Deal: gas usage and eth_call analysis', { timeout: 30000 }, async () => {
  const { ethers } = await hre.network.create();

  const [seller, buyer] = await ethers.getSigners();

  // Deploy the contract. BuyerType.B2C = 0.
  const deal = await ethers.deployContract('Deal', [buyer.address, 0]);
  await deal.waitForDeployment();

  // Prints actual values from a mined transaction receipt.
  async function printGas(label, txPromise) {
    const tx = await txPromise;
    const receipt = await tx.wait();

    const gasUsed = receipt.gasUsed;
    const effectiveGasPrice =
      receipt.gasPrice ?? receipt.effectiveGasPrice;

    const fee = gasUsed * effectiveGasPrice;

    console.log(`\n${label}`);
    console.log('Transaction hash:', receipt.hash);
    console.log('Block number:', receipt.blockNumber);
    console.log('gasUsed:', gasUsed.toString());
    console.log('effectiveGasPrice (wei):', effectiveGasPrice.toString());
    console.log('Transaction fee (wei):', fee.toString());

    return receipt;
  }

  // 1. Seller lists a product.
  await printGas(
    '1. listProduct',
    deal.connect(seller).listProduct('Coffee', 10n, 10000n)
  );

  // 2. Buyer creates an order.
  await printGas(
    '2. sendOrder',
    deal.connect(buyer).sendOrder(
      0n,
      2n,
      { x: 1000n, y: 1000n, init: true }
    )
  );

  // 3. Seller sends an invoice.
  await printGas(
    '3. sendInvoice',
    deal.connect(seller).sendInvoice(0n)
  );

  // 4. Buyer pays the invoice.
  // 20,000 (products) + 1,502 (shipping) + 500 (courier) = 22,002 wei.
  await printGas(
    '4. payInvoice',
    deal.connect(buyer).payInvoice(0n, { value: 22002n })
  );

  // 5. Seller confirms the order.
  await printGas(
    '5. confirmOrder',
    deal.connect(seller).confirmOrder(0n, 0n)
  );

  // Read order data using eth_call (view function).
  // This does not create a transaction or require a transaction fee.
  const order = await deal.getOrder.staticCall(0n);

  console.log('\nETH_CALL: getOrder(0)');
  console.log('Order ID:', order.id.toString());
  console.log('Quantity:', order.quantity.toString());
  console.log('Order total:', order.total.toString());
  console.log('Order status:', order.status.toString());

  assert.equal(order.id, 0n);
  assert.equal(order.quantity, 2n);
  assert.equal(order.total, 20000n);
  assert.equal(order.status, 1n); // CONFIRMED
});