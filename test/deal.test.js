
import test from 'node:test';
import assert from 'node:assert/strict';
import hre from 'hardhat';

const { ethers } = await hre.network.create();

async function deployDeal(buyerType = 0) {
  const [seller, buyer, courier, stranger] = await ethers.getSigners();

  const sellerAddress = await seller.getAddress();
  const buyerAddress = await buyer.getAddress();
  const courierAddress = await courier.getAddress();

  const deal = await ethers.deployContract('Deal', [buyerAddress, buyerType]);
  await deal.waitForDeployment();

  return {
    deal,
    seller,
    buyer,
    courier,
    stranger,
    sellerAddress,
    buyerAddress,
    courierAddress,
  };
}

async function preparePaidOrder(deal, seller, buyer, invoiceAmount = 22002n) {
  // 1. Seller list product
  await (await deal.connect(seller).listProduct('Coffee', 10n, 10000n)).wait();

  // 2. Buyer send (create) order
  await (
    await deal.connect(buyer).sendOrder(
      0n,
      2n,
      { x: 1000n, y: 1000n, init: true }
    )
  ).wait();

  // 3. Seller send invoice
  await (await deal.connect(seller).sendInvoice(0n)).wait();

  // 4. Buyer pay invoice
  // 20 000 order total + 1 502 shipping fee + 500 courier fee.
  await (await deal.connect(buyer).payInvoice(0n, { value: invoiceAmount })).wait();
}

async function prepareConfirmedOrder(deal, seller, buyer, courier, courierAddress) {
  await preparePaidOrder(deal, seller, buyer, 22002n);

  // Seller confirms order
  await (await deal.connect(seller).confirmOrder(0n, 0n)).wait();

  // Seller registers courier
  // 0 = CourierElligibility.B2C
  await (await deal.connect(seller).registerCourier(courierAddress, 'Test Courier', 0)).wait();

  // Seller list job
  await (await deal.connect(seller).listJob(0n, 0n)).wait();

  // Courier claims job
  await (await deal.connect(courier).assignCourier(0n)).wait();
}

test('Deal: whole order fulfillment flow', { timeout: 30000 }, async () => {
  const {
    deal,
    seller,
    buyer,
    courier,
    sellerAddress,
    courierAddress,
  } = await deployDeal();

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
  await (await deal.connect(courier).beginDelivery(0n)).wait();

  // 10. Courier deliver
  await (await deal.connect(courier).completeDelivery(0n, 0n)).wait();

  // 11. Buyer confirm delivered
  await (await deal.connect(buyer).claimDelivery(0n, 0n)).wait();

  const receivedOrder = await deal.getOrder(0n);
  assert.equal(receivedOrder.shipmentStatus, 6n); // RECEIVED

  // 12. Seller complete order
  await (await deal.completeOrder(0n)).wait();

  // Status and payout checks
  const order = await deal.getOrder(0n);

  assert.equal(order.status, 3n); // COMPLETE
  assert.equal(await deal.payouts(sellerAddress), 21502n);
  assert.equal(await deal.payouts(courierAddress), 500n);
  assert.equal(await deal.orderEscrow(0n), 0n);

  // Seller releases payment
  await (await deal.connect(seller).releasePayment(0n)).wait();

  // Courier releases payment
  await (await deal.connect(courier).releasePayment(0n)).wait();

  // Payouts have been transferred
  assert.equal(await deal.payouts(sellerAddress), 0n);
  assert.equal(await deal.payouts(courierAddress), 0n);
  assert.equal(await deal.orderPaidOut(0n, sellerAddress), true);
  assert.equal(await deal.orderPaidOut(0n, courierAddress), true);
  assert.equal(await ethers.provider.getBalance(await deal.getAddress()), 0n);
});

test('Deal: payouts are released per order', { timeout: 30000 }, async () => {
  const {
    deal,
    seller,
    buyer,
    courier,
    sellerAddress,
    courierAddress,
  } = await deployDeal();

  await (await deal.connect(seller).listProduct('Coffee', 10n, 10000n)).wait();

  // Buyer creates two separate orders
  await (await deal.connect(buyer).sendOrder(
    0n,
    2n,
    { x: 1000n, y: 1000n, init: true }
  )).wait();

  await (await deal.connect(buyer).sendOrder(
    0n,
    2n,
    { x: 1000n, y: 1000n, init: true }
  )).wait();

  // Seller sends invoices
  await (await deal.connect(seller).sendInvoice(0n)).wait();
  await (await deal.connect(seller).sendInvoice(1n)).wait();

  // Buyer pays both invoices
  await (await deal.connect(buyer).payInvoice(0n, { value: 22002n })).wait();
  await (await deal.connect(buyer).payInvoice(1n, { value: 22002n })).wait();

  // Seller confirms both orders
  await (await deal.connect(seller).confirmOrder(0n, 0n)).wait();
  await (await deal.connect(seller).confirmOrder(0n, 1n)).wait();

  // Seller registers courier and lists both jobs
  await (await deal.connect(seller).registerCourier(courierAddress, 'Test Courier', 0)).wait();
  await (await deal.connect(seller).listJob(0n, 0n)).wait();
  await (await deal.connect(seller).listJob(1n, 1n)).wait();

  // Courier claims both jobs
  await (await deal.connect(courier).assignCourier(0n)).wait();
  await (await deal.connect(courier).assignCourier(1n)).wait();

  // Both shipments are delivered and received
  await (await deal.connect(courier).beginDelivery(0n)).wait();
  await (await deal.connect(courier).completeDelivery(0n, 0n)).wait();
  await (await deal.connect(buyer).claimDelivery(0n, 0n)).wait();
  await (await deal.connect(seller).completeOrder(0n)).wait();

  await (await deal.connect(courier).beginDelivery(1n)).wait();
  await (await deal.connect(courier).completeDelivery(1n, 1n)).wait();
  await (await deal.connect(buyer).claimDelivery(1n, 1n)).wait();
  await (await deal.connect(seller).completeOrder(1n)).wait();

  assert.equal(await deal.payouts(sellerAddress), 43004n);
  assert.equal(await deal.payouts(courierAddress), 1000n);

  // Seller withdraws only the payout from the first order
  await (await deal.connect(seller).releasePayment(0n)).wait();

  assert.equal(await deal.payouts(sellerAddress), 21502n);
  assert.equal(await deal.orderPayouts(0n, sellerAddress), 0n);
  assert.equal(await deal.orderPayouts(1n, sellerAddress), 21502n);

  // Courier can still withdraw the payout from the first order
  await (await deal.connect(courier).releasePayment(0n)).wait();

  assert.equal(await deal.payouts(courierAddress), 500n);
  assert.equal(await deal.orderPayouts(1n, courierAddress), 500n);
});

test('Deal: permissions and invalid data', { timeout: 30000 }, async () => {
  const {
    deal,
    seller,
    buyer,
    stranger,
  } = await deployDeal();

  // Non-seller cannot list a product
  await assert.rejects(async () => {
    await deal.connect(stranger).listProduct('Coffee', 10n, 10000n);
  });

  // Buyer cannot list a product
  await assert.rejects(async () => {
    await deal.connect(buyer).listProduct('Coffee', 10n, 10000n);
  });

  // Seller cannot list product with zero stock
  await assert.rejects(async () => {
    await deal.connect(seller).listProduct('Coffee', 0n, 10000n);
  });

  // Seller cannot list product with zero price
  await assert.rejects(async () => {
    await deal.connect(seller).listProduct('Coffee', 10n, 0n);
  });

  // Seller cannot list product with empty name
  await assert.rejects(async () => {
    await deal.connect(seller).listProduct('', 10n, 10000n);
  });

  await (await deal.connect(seller).listProduct('Coffee', 10n, 10000n)).wait();

  // Seller cannot send order
  await assert.rejects(async () => {
    await deal.connect(seller).sendOrder(
      0n,
      2n,
      { x: 1000n, y: 1000n, init: true }
    );
  });

  // Stranger cannot send order
  await assert.rejects(async () => {
    await deal.connect(stranger).sendOrder(
      0n,
      2n,
      { x: 1000n, y: 1000n, init: true }
    );
  });

  // Buyer cannot order unavailable product
  await assert.rejects(async () => {
    await deal.connect(buyer).sendOrder(
      1n,
      1n,
      { x: 1000n, y: 1000n, init: true }
    );
  });

  // Buyer cannot order zero quantity
  await assert.rejects(async () => {
    await deal.connect(buyer).sendOrder(
      0n,
      0n,
      { x: 1000n, y: 1000n, init: true }
    );
  });

  // Buyer cannot order more than available stock
  await assert.rejects(async () => {
    await deal.connect(buyer).sendOrder(
      0n,
      11n,
      { x: 1000n, y: 1000n, init: true }
    );
  });

  // Buyer cannot use invalid location
  await assert.rejects(async () => {
    await deal.connect(buyer).sendOrder(
      0n,
      1n,
      { x: 1000n, y: 1000n, init: false }
    );
  });

  // Only seller can register courier
  await assert.rejects(async () => {
    await deal.connect(buyer).registerCourier(
      await stranger.getAddress(),
      'Test Courier',
      0
    );
  });

  // Seller cannot register zero address
  await assert.rejects(async () => {
    await deal.connect(seller).registerCourier(
      ethers.ZeroAddress,
      'Test Courier',
      0
    );
  });
});

test('Deal: incorrect action order and repeated actions', { timeout: 30000 }, async () => {
  const {
    deal,
    seller,
    buyer,
    courier,
    courierAddress,
  } = await deployDeal();

  await (await deal.connect(seller).listProduct('Coffee', 10n, 10000n)).wait();

  await (
    await deal.connect(buyer).sendOrder(
      0n,
      2n,
      { x: 1000n, y: 1000n, init: true }
    )
  ).wait();

  // Seller cannot confirm order before sending invoice
  await assert.rejects(async () => {
    await deal.connect(seller).confirmOrder(0n, 0n);
  });

  // Seller cannot list job before order is confirmed
  await assert.rejects(async () => {
    await deal.connect(seller).listJob(0n, 0n);
  });

  await (await deal.connect(seller).sendInvoice(0n)).wait();

  // Seller cannot send the same invoice twice
  await assert.rejects(async () => {
    await deal.connect(seller).sendInvoice(0n);
  });

  // Buyer cannot pay incorrect amount
  await assert.rejects(async () => {
    await deal.connect(buyer).payInvoice(0n, { value: 22001n });
  });

  // Buyer cannot pay invoice that does not exist
  await assert.rejects(async () => {
    await deal.connect(buyer).payInvoice(1n, { value: 22002n });
  });

  await (await deal.connect(buyer).payInvoice(0n, { value: 22002n })).wait();

  // Buyer cannot pay the same invoice twice
  await assert.rejects(async () => {
    await deal.connect(buyer).payInvoice(0n, { value: 22002n });
  });

  await (await deal.connect(seller).confirmOrder(0n, 0n)).wait();

  // Seller cannot confirm the same order twice
  await assert.rejects(async () => {
    await deal.connect(seller).confirmOrder(0n, 0n);
  });

  // Seller cannot confirm order with incorrect product id
  await assert.rejects(async () => {
    await deal.connect(seller).confirmOrder(1n, 0n);
  });

  // Courier cannot claim job before it is listed
  await (await deal.connect(seller).registerCourier(courierAddress, 'Test Courier', 0)).wait();

  await assert.rejects(async () => {
    await deal.connect(courier).assignCourier(0n);
  });

  await (await deal.connect(seller).listJob(0n, 0n)).wait();

  await (await deal.connect(courier).assignCourier(0n)).wait();

  // Courier cannot claim the same job twice
  await assert.rejects(async () => {
    await deal.connect(courier).assignCourier(0n);
  });

  // Courier cannot begin delivery twice
  await (await deal.connect(courier).beginDelivery(0n)).wait();

  await assert.rejects(async () => {
    await deal.connect(courier).beginDelivery(0n);
  });

  // Courier cannot complete delivery for an incorrect order
  await assert.rejects(async () => {
    await deal.connect(courier).completeDelivery(0n, 1n);
  });

  // Courier completes delivery
  await (await deal.connect(courier).completeDelivery(0n, 0n)).wait();

  await assert.rejects(async () => {
    await deal.connect(courier).completeDelivery(0n, 0n);
  });

  // Buyer cannot claim delivery for an incorrect order
  await assert.rejects(async () => {
    await deal.connect(buyer).claimDelivery(0n, 1n);
  });

  // Buyer claims delivery
  await (await deal.connect(buyer).claimDelivery(0n, 0n)).wait();

  await assert.rejects(async () => {
    await deal.connect(buyer).claimDelivery(0n, 0n);
  });

  await (await deal.connect(seller).completeOrder(0n)).wait();

  // Seller cannot complete the same order twice
  await assert.rejects(async () => {
    await deal.connect(seller).completeOrder(0n);
  });
});

test('Deal: buyer cancels an unconfirmed paid order', { timeout: 30000 }, async () => {
  const {
    deal,
    seller,
    buyer,
  } = await deployDeal();

  await preparePaidOrder(deal, seller, buyer);

  assert.equal(await deal.orderEscrow(0n), 22002n);
  assert.equal(await ethers.provider.getBalance(await deal.getAddress()), 22002n);

  // Buyer cancels order before seller confirms it
  await (await deal.connect(buyer).cancelUnconfirmedOrder(0n)).wait();

  const order = await deal.getOrder(0n);
  const invoice = await deal.getInvoice(0n);

  assert.equal(order.status, 5n); // CANCELLED
  assert.equal(invoice.status, 3n); // CANCELLED
  assert.equal(await deal.orderEscrow(0n), 0n);
  assert.equal(await ethers.provider.getBalance(await deal.getAddress()), 0n);

  // Buyer cannot cancel the same order twice
  await assert.rejects(async () => {
    await deal.connect(buyer).cancelUnconfirmedOrder(0n);
  });

  // Seller cannot confirm cancelled order
  await assert.rejects(async () => {
    await deal.connect(seller).confirmOrder(0n, 0n);
  });
});

test('Deal: courier permissions and eligibility', { timeout: 30000 }, async () => {
  const {
    deal,
    seller,
    buyer,
    courier,
    stranger,
    courierAddress,
  } = await deployDeal(1); // 1 = BuyerType.B2B

  await preparePaidOrder(deal, seller, buyer, 23020n);

  await (await deal.connect(seller).confirmOrder(0n, 0n)).wait();

  // Seller registers a B2C courier
  // 0 = CourierElligibility.B2C
  await (await deal.connect(seller).registerCourier(courierAddress, 'Test Courier', 0)).wait();

  await (await deal.connect(seller).listJob(0n, 0n)).wait();

  // Stranger cannot claim courier job
  await assert.rejects(async () => {
    await deal.connect(stranger).assignCourier(0n);
  });

  // B2C courier cannot take a B2B order
  await assert.rejects(async () => {
    await deal.connect(courier).assignCourier(0n);
  });

  // Buyer cannot begin delivery
  await assert.rejects(async () => {
    await deal.connect(buyer).beginDelivery(0n);
  });
});

test('Deal: manual dispute and payout accounting', { timeout: 30000 }, async () => {
  const {
    deal,
    seller,
    buyer,
    courier,
    sellerAddress,
    buyerAddress,
    courierAddress,
  } = await deployDeal();

  await prepareConfirmedOrder(deal, seller, buyer, courier, courierAddress);

  // Payout management before dispute
  assert.equal(await deal.payouts(sellerAddress), 21502n);
  assert.equal(await deal.payouts(courierAddress), 500n);

  // Buyer opens dispute
  // 5 = DisputeReason.OTHER
  await (await deal.connect(buyer).disputeOrder(0n, 5)).wait();

  // Dispute cannot be opened twice
  await assert.rejects(async () => {
    await deal.connect(buyer).disputeOrder(0n, 5);
  });

  // Review dispute
  await (await deal.reviewDispute(0n)).wait();

  // Buyer submits additional information
  await (await deal.connect(buyer).submitDisputeInfo(
    0n,
    'The received product does not match the order.',
    'https://example.com/evidence'
  )).wait();

  // Buyer cannot submit information twice
  await assert.rejects(async () => {
    await deal.connect(buyer).submitDisputeInfo(
      0n,
      'Additional information',
      ''
    );
  });

  // Seller approves refund
  await (await deal.connect(seller).resolveManualDispute(0n, true)).wait();

  // Payouts are transferred from seller and courier to buyer's accounting balance
  assert.equal(await deal.payouts(sellerAddress), 0n);
  assert.equal(await deal.payouts(courierAddress), 0n);
  assert.equal(await deal.payouts(buyerAddress), 22002n);

  // Buyer withdraws the approved refund
  await (await deal.connect(buyer).releasePayment(0n)).wait();

  assert.equal(await deal.payouts(buyerAddress), 0n);
  assert.equal(await deal.orderPaidOut(0n, buyerAddress), true);
  assert.equal(await ethers.provider.getBalance(await deal.getAddress()), 0n);

  // Seller cannot resolve the same dispute twice
  await assert.rejects(async () => {
    await deal.connect(seller).resolveManualDispute(0n, true);
  });
});
