import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs/promises';
import * as ethers from 'ethers';

test('Deal: whole order fulfillment flow', { timeout: 30000 }, async () => {
  const rpcUrl = 'http://127.0.0.1:8545';
  const provider = new ethers.JsonRpcProvider(rpcUrl);

  try {
    const [seller, buyer, courier] = await Promise.all([
      provider.getSigner(0),
      provider.getSigner(1),
      provider.getSigner(2),
    ]);

    const sellerAddress = await seller.getAddress();
    const buyerAddress = await buyer.getAddress();
    const courierAddress = await courier.getAddress();

    const artifact = JSON.parse(
      await fs.readFile(new URL('../artifacts/contracts/Deal.sol/Deal.json', import.meta.url), 'utf8')
    );

    // Idiegimas 0 = BuyerType.B2C
    const factory = new ethers.ContractFactory(artifact.abi, artifact.bytecode, seller);

    const deal = await factory.deploy(buyerAddress, 0);
    await deal.waitForDeployment();

    // 1. Seller list product
    await (await deal.listProduct('Coffee', 10n, 10000n)).wait();

    // 2. Buyer send (create) order
    await (
      await deal.connect(buyer).sendOrder(
        0n,
        2n,
        { x: 1000n, y: 1000n, init: true }
      )
    ).wait();

    // 3. Seller send invoice
    await (await deal.sendInvoice(0n)).wait();

    // 4. Buyer pay invoice
    // 20 000 order total + 1 502 shipping fee + 500 courier fee.
    await (await deal.connect(buyer).payInvoice(0n, { value: 22002n })).wait();

    assert.equal(await deal.orderEscrow(0n), 22002n);

    // Buyer cannot list job
    await assert.rejects(async () => {
      await deal.connect(buyer).listJob(0n, 0n);
    });

    // Seller confirms order
    await (await deal.confirmOrder(0n, 0n)).wait();
    // Payout management
    assert.equal(await deal.payouts(sellerAddress), 21502n);
    assert.equal(await deal.orderEscrow(0n), 500n);

    // 6. Seller registers courier 
    // 0 = CourierElligibility.B2C
    await (await deal.registerCourier(courierAddress, 'Test Courier', 0)).wait();

    // 7. Seller list job
    await (await deal.listJob(0n, 0n)).wait();

    // 8. Courier claims job
    await (await deal.connect(courier).assignCourier(0n)).wait();
    // Payout management
    assert.equal(await deal.payouts(courierAddress), 500n);
    assert.equal(await deal.orderEscrow(0n), 0n);

    // 9. Courier begin
    await (
      await deal.connect(courier).beginDelivery(0n)
    ).wait();

    // 10. Courier deliver
    await (
      await deal.connect(courier).completeDelivery(0n,0n)
    ).wait();

    // 11. Buyer confirm delivered
    await (
      await deal.connect(buyer).claimDelivery(0n,0n)
    ).wait();

    // 12. Seller complete order
    await (await deal.completeOrder(0n)).wait();

    // Status and payout checks
    const order = await deal.orders(0n);

    assert.equal(order.status, 3n); // COMPLETE
    assert.equal(await deal.payouts(sellerAddress), 21502n);
    assert.equal(await deal.payouts(courierAddress), 500n);
    assert.equal(await deal.orderEscrow(0n), 0n);

  } finally {
    await provider.destroy();
  }
});