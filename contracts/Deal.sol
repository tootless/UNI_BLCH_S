// SPDX-License-Identifier: MIT
pragma solidity ^0.8.30;

/// Deal.sol is a smart contract (s.c.) that defines the sequence of functions for one transaction (v1.0: one order of one type of product)
/// This means 1 Buyer, 1 Seller (owner of s.c.), 1 Courier
/// Assigns each order to a shipment, so that in next versions there is a way to expand to multiple orders in one shipment, and multiple shipments.
/// It is equiped to deal with logistical differences between B2C and B2B orders, which is determined solely by the quantity of order.

contract Deal {
/// Addresses

    address contract_addr = address(this);

    // Initiate Buyer and Seller profiles
    Seller public seller;
    Buyer public buyer;

/// Events 
    
    // For every listProduct()
    event ProductListed(uint indexed product_id, string name, uint stock, uint price);
    // Changes OrderStatus to PENDING
    event OrderSent(uint indexed order_id, uint indexed product_id, uint quantity, address buyer);
    // Changes OrderStatus to CONFIRMED
    event OrderConfirmed(uint indexed order_id);
    // Changes OrderStatus to COMPLETE
    event OrderComplete(uint indexed order_id, address buyer);
    // Changes InvoiceStatus to UNPAID
    event InvoiceSent(uint indexed invoice_id, uint indexed order_id, address buyer);
    // Cancels order before payment is confirmed
    event OrderCancelled(uint indexed order_id, address indexed buyer, uint refund_amount);
    // Changes InvoiceStatus to PAID
    event InvoicePaid(uint indexed invoice_id, uint amount, address buyer);
    // Associates Order with Shipment
    // Changes ShipmentStatus to CREATED
    event ShipmentCreated(uint indexed shipment_id, uint indexed order_id);
    event JobListed(uint indexed shipment_id);
    event JobClaimed(uint indexed shipment_id);
    event DeliveryBegin(uint indexed shipment_id, uint out_timestamp);
    event DeliveryComplete(uint indexed shipment_id, uint indexed order_id, uint out_timestamp, uint drop_timestamp, uint time_passed);
    event DeliveryReceived(uint indexed order_id, address buyer);
    event PaymentReleased(address indexed receiver, uint amount);

    event DisputeOpen(uint indexed order_id, address indexed buyer, DisputeReason reason);
    // End of Dispute handling
    // fault_addr is the person whose payout gets decreased
    event DisputeResolved(uint indexed dispute_id, DisputeReason reason);
    // Buyer inputs additional info for manual review
    event DisputeInfoSubmitted(uint indexed dispute_id);

/// Data

    struct Seller {
        address addr;
        string name;

        bool init;
    }

    // Based on BuyerType, the process specifications for b2c and b2b are determined
    enum BuyerType {
        B2C,
        B2B
    }

    // B2C or B2B type buyer
    struct Buyer {
        address addr;
        string name;

        BuyerType buyer_type;
        bool init;
    }

    // Based on CourierElligibility, couriers are able to pick different jobs
    enum CourierElligibility {
        B2C,
        B2B
    }

    // Part of Seller company, one courier for every shipment   
    struct Courier {
        address addr;
        string name;

        // If B2C: can take B2C jobs (<= 20 quantity)
        // If B2B: can take B2C and B2B jobs (any quantity)
        CourierElligibility elligibility;

        bool init;
    }

    // Any product
    // There are no categories of items, just name
    struct Product {
        uint id;
        string name;
        // Total quantity of specific product
        uint stock;
        uint price;

        // Is available
        bool init;
    }
    
    // Stores x y coordinates of drop off location
    // If BuyerType B2C -> parcel box, if B2B -> custom location
    struct Location {
        uint x;
        uint y;

        bool init;
    }

    // Enum of possible statuses of Shipment
    enum ShipmentStatus {
        // Shipment is created but courier not assigned
        PENDING,
        // this has to be removed
        CREATED,
        // Open to be claimed by courier
        LISTED,
        // Job claimed, Courier is assigned to Shipment
        ASSIGNED,
        // Transit state
        DELIVERING,
        // Available for pick-up by buyer
        DELIVERED,
        // Received by Buyer
        RECEIVED
    }

    // Types of drop off location
    // b2c: parcel box, b2b: custom location
    enum DeliveryType {
        PARCEL_BOX,
        CUSTOM_LOCATION
    }

    // Shipment of order(s). Can contain only one order for v0.1
    // Shipment is carried out by Seller-assigned Courier
    struct Shipment {
        uint shipment_id;
        // Order in shipment. Later versions turn this into array
        uint order_id;
        address courier_addr;
        address buyer;
        // Price of shipping. Based on BuyerType (seller pay)
        uint total;
        // Store how much courier gets
        uint courier_fee;
        // Date of ship out
        uint out_timestamp;
        // Date of drop off
        uint drop_timestamp;
        // Final deadline of order pickup - b2b: pickup timestamp of the current cycle (e.g. 'day (1, 2 or 3), time xx:xx')
        uint deadline_timestamp;
        // Location
        Location drop_location;
        // Type of drop off location
        DeliveryType delivery_type;

        ShipmentStatus status;
        bool init;
    }

    // Enum of possible statuses of Order
    enum OrderStatus {
        PENDING,
        CONFIRMED,
        // Buyer received from location
        DELIVERED,
        // Payout managed, after this payment released and it's the end of the main flow - does not mean that payments have been made
        COMPLETE,
        // Dispute under review
        DISPUTED,
        // Cancel for any reason, end of flow with refund - it's also just a form of a dispute
        CANCELLED
    }

    // Buyer's order
    struct Order {
        uint order_id;
        address buyer_addr;
        uint product_id;
        uint quantity;
        // Price of goods * quantity
        uint total;
        // Initialised shipment, that (v1.0) every new order creates. later it will be determined by size of latest unfilled shipment
        Shipment order_shipment;

        // These two vars are 0'd before dispute is open
        DisputeReason disputeReason;
        bool disputed;

        // After order is COMPLETE, this is assigned true when eth is transferred
        bool paid_out;

        OrderStatus status;
        bool init;
    }

    // Enum of possible statuses of Invoice. Used to differenciate between process specifications
    enum InvoiceStatus {
        UNPAID,
        FROZEN,
        PAID,
        CANCELLED,
        OVERDUE
    }

    struct Invoice {
        uint invoice_id;
        uint order_id;
        // Price of order + courier fee (eventually include distance calculation in the courier fee)
        uint total;
        uint creation_timestamp;
        // 1 day after creation_timestamp
        uint payment_deadline;

        InvoiceStatus status;
        bool init;
    }
    
    // Dispute can be resolved automatically and manually, depends on the DisputeReason
    enum DisputeType {
        NONE, // Undefined
        // Contract resolves
        AUTOMATIC,
        // Seller reviews
        MANUAL
    }

    // Some predefined reasons for dispute - this allows for sorting into manual and automatic
    enum DisputeReason {
        NONE, // Undefined
        NOT_DELIVERED, // auto, courier fault, full refund
        DAMAGED, // auto, seller fault, full refund
        WRONG_PRODUCT, // auto, seller fault, full refund
        // General cancelation - result depends on time of dispute opening
        CANCEL_REQUEST,
        OTHER // manual
    }

    enum DisputeStatus {
        NONE,
        OPEN,
        UNDER_REVIEW,
        RESOLVED
    }

    // Dispute is opened, reviewed either manually or automatically, resolved (diff logic for types), closed
    // Disputes can be opened if the order is not completed, completion is end of contract, so after that its final
    struct Dispute {
        uint id;
        uint order_id;
        uint shipment_id;

        DisputeType disputeType;
        DisputeReason reason;
        DisputeStatus status;

        // Manual review fields
        string additionalInfo;
        string evidenceURI; // a link to images for example
        bool infoSubmitted;

        bool init;
    }   
    
    // Store relevant data - this part is designed for later versions, at the moment only saves one point of data per structure
    mapping(uint => Order) public orders;
    mapping(uint => Invoice) public invoices;
    mapping(uint => Product) public products;
    mapping(uint => Shipment) public shipments;
    mapping(uint => Dispute) public disputes;

    // Store all courier profiles
    mapping(uint => Courier) couriers;
    // This is used to find specific courier by address, e.g. msg.sender
    mapping(address => uint) courier_ids;

    // Better payment resolution
    mapping(uint => uint) public orderInvoiceId;

    // In this version, it is just a temporary balance holder (should be used instead of contract's balance frankly)
    mapping(uint => uint) public orderEscrow;
    mapping(uint => bool) public payoutsAllocated;

    // Because withdrawal system for both buyer and courier
    mapping(uint => mapping(address => bool)) public orderPaidOut;

    // Store all payouts (they show where the wei that s.c. holds has to go -> people usually call this balances)
    mapping(address => uint) public payouts;

    // Sequences aka ids
    uint orderseq;
    uint invoiceseq;
    uint productseq;
    uint shipmentseq;
    uint disputeseq;
    uint courierseq;

/// View functions

function getProduct(uint productId) external view returns (
    uint id,
    string memory name,
    uint stock,
    uint price,
    bool init
) {
    Product storage p = products[productId];
    return (p.id, p.name, p.stock, p.price, p.init);
}

function getOrder(uint orderId) external view returns (
    uint id,
    address buyerAddr,
    uint productId,
    uint quantity,
    uint total,
    uint status,
    bool init,
    uint shipmentId,
    address courierAddr,
    uint shippingFee,
    uint courierFee,
    uint shipmentStatus
) {
    Order storage o = orders[orderId];
    Shipment storage s = shipments[o.order_shipment.shipment_id];

    return (
        o.order_id,
        o.buyer_addr,
        o.product_id,
        o.quantity,
        o.total,
        uint(o.status),
        o.init,
        o.order_shipment.shipment_id,
        s.courier_addr,
        o.order_shipment.total,
        o.order_shipment.courier_fee,
        uint(s.status)
    );
}

function getInvoice(uint invoiceId) external view returns (
    uint id,
    uint orderId,
    uint total,
    uint status,
    bool init
) {
    Invoice storage i = invoices[invoiceId];

    return (
        i.invoice_id,
        i.order_id,
        i.total,
        uint(i.status),
        i.init
    );
}

function getCounters() external view returns (
    uint productCount,
    uint orderCount,
    uint invoiceCount,
    uint shipmentCount
) {
    return (productseq, orderseq, invoiceseq, shipmentseq);
}


/// Modifiers

    modifier onlySeller() {
        require(msg.sender == seller.addr);
        _;  // continue executing rest of method body
    }

    modifier onlyBuyer() {
        require(msg.sender == buyer.addr);
        _; 
    }

    // Checks from registered couriers
    modifier onlyCourier(uint courier_id) {
        require(msg.sender == couriers[courier_id].addr);
        _; 
    }

    modifier notDisputed(uint order_id) {
        require(orders[order_id].status != OrderStatus.DISPUTED,
            "Order is disputed");
        _;
    }   

/// Other functions

    function registerBuyer() public {

    }

    // Seller registers a Courier account
    function registerCourier(address courier_addr, string memory courier_name, CourierElligibility eligibility) public onlySeller {
        require(courier_addr != address(0), 
                "Invalid courier address");
        require(!couriers[courierseq].init, 
                "Courier already exists");

        couriers[courierseq] = Courier(courier_addr, courier_name,eligibility, true);
        courier_ids[courier_addr] = courierseq;
        courierseq++;
    }

    function getDeliveryType() public view returns (DeliveryType){
        return (buyer.buyer_type == BuyerType.B2C) ? DeliveryType.PARCEL_BOX : DeliveryType.CUSTOM_LOCATION;
    }
    
    // Adds/removes payout for receiver and removes/adds for sender
    // Checks contract balance
    // Amount can be negative
    // Amount must be converted to (int256) when using function, payouts are uint as well so no worries
    function distributePayout(address sender_addr, address receiver_addr, int256 amount) internal {
        require(amount != type(int256).min, 
                "Invalid amount");

        // Sender -> receiver
        if (amount > 0) {
            uint256 value = uint256(amount);

            require(payouts[sender_addr] >= value,
                    "Insufficient sender balance");

            payouts[sender_addr] -= value;
            payouts[receiver_addr] += value;
        }
        // Receiver -> sender
        else if (amount < 0) {
            uint256 value = uint256(-amount);

            require(payouts[receiver_addr] >= value,
                    "Insufficient receiver balance");

            payouts[receiver_addr] -= value;
            payouts[sender_addr] += value;
        }
    }

    // Allocates the escrow balances to old payout balances before finalising payment
    function reallocatePayouts(uint order_id) internal {
        require(!payoutsAllocated[order_id],
                "Payouts already reallocated");

        Order storage o = orders[order_id];

        uint courier_fee = o.order_shipment.courier_fee;
        uint seller_amount = o.total + o.order_shipment.total;

        require(orderEscrow[order_id] == seller_amount + courier_fee,
                "Escrow balance is not equal to invoice payment");

        address courier_addr = shipments[o.order_shipment.shipment_id].courier_addr;
        require(courier_addr != address(0),
                "Courier not assigned");

        // Remove money from escrow and add to payouts
        orderEscrow[order_id] = 0;

        payouts[seller.addr] += seller_amount;
        payouts[courier_addr] += courier_fee;

        payoutsAllocated[order_id] = true;
    }

    // Calculates Courier fee in wei
    // Courier fee is the exact extra pay (on top of general fare and difficulty, eventually) the Courier will get and seller will pay
    function calculateCourierFee(uint order_quantity) public pure returns (uint){
        // <= 20 order quantity
        uint b2c_fee = 500;
        // > 20 order quantity
        uint b2b_fee = 1000;

        return (order_quantity <= 20 ? b2c_fee : b2b_fee);
    }

    // Calculates Shipping fee in wei
    // Shipping fee is the pay the seller will get and buyer must pay
    // Based on buyer type and location
    function calculateShippingFee(Location memory chosen_location) public view returns (uint){
        uint b2c_fee = 1500 + (chosen_location.x + chosen_location.y) / 1000; 
        uint b2b_fee = 2500 + (chosen_location.x + chosen_location.y) / 100;

        return (buyer.buyer_type == BuyerType.B2C ? b2c_fee : b2b_fee);
    }

    // Checks if courier is elligible (B2B -> B2C and B2B orders, B2C -> only B2C orders)
    // Called by Courier ONLY, it is not checked in this function
    function isElligibleCourier(uint courier_id) internal view returns (bool){
        require(couriers[courier_id].init, 
                "Courier does not exist");

        // B2B courier, B2B and B2C buyer
        if(couriers[courier_id].elligibility == CourierElligibility.B2B 
           && (buyer.buyer_type == BuyerType.B2B || buyer.buyer_type == BuyerType.B2C) ) return true;
        // B2C courier, B2C buyer
        else if(couriers[courier_id].elligibility == CourierElligibility.B2C
                && buyer.buyer_type == BuyerType.B2C ) return true;
        
        return false;
    }

    // Checks if location adheres to rules:
    // B2C: must be a location that corresponds to one of the parcel boxes
    // B2B: must be a location that does not correspond to any parcel box 
    //      must be within a 20000 meter radius of any parcel box - not v1.0
    function isValidLocation(uint order_id, Location memory chosen_location) internal pure returns (bool) {
        // temporary
        return chosen_location.init;
    }

    // For manual review, buyer submits additional information in the form of an explanation and any images if can provide
    function submitDisputeInfo(uint dispute_id,string calldata additionalInfo, string calldata evidenceURI) external {
        Dispute storage d = disputes[dispute_id];

        require(d.init, 
                "Dispute does not exist");
        require(d.status == DisputeStatus.UNDER_REVIEW,
                "Dispute is not under review");
        require(msg.sender == orders[d.order_id].buyer_addr,
                "Only buyer");
        require(bytes(additionalInfo).length > 0,
                "Additional information cannot be empty");
        require(!d.infoSubmitted, 
                "Information already submitted");

        d.additionalInfo = additionalInfo;
        d.evidenceURI = evidenceURI;
        d.infoSubmitted = true;

        emit DisputeInfoSubmitted(dispute_id);
    }
    
/// Sequence functions, markings "(1)", "(2)", ... represent the sequence of order fulfillment flow

    // C-tor of S.C.
    // buyerType "B2C" or "B2B" chosen on registration
    constructor(address buyerAddr, BuyerType buyerType){
        // Seller is owner of contract
        seller = Seller(msg.sender, "Seller", true);
        buyer = Buyer(buyerAddr, "Buyer", buyerType, true);
    }

    // (1) Seller lists a product
    function listProduct(string memory product_name, uint product_stock, uint product_price) public{
        require(msg.sender == seller.addr);
        // Check product rules
        require(product_stock > 0);
        require(product_price > 0);
        // Check that product name is not empty (compare bytes with etherium built in hash function)
        string memory empty = "";
        require(keccak256(bytes(product_name)) != keccak256(bytes(empty)));

        products[productseq] = Product(productseq, product_name, product_stock, product_price, true);

        emit ProductListed(productseq, product_name, product_stock, product_price);
        productseq++;
    }
    
    // (2) Buyer places an order, initialises new shipment
    function sendOrder(uint product_id, uint quantity, Location memory chosen_location) public {
        require(msg.sender == buyer.addr,
                "Only buyer can place order");
        // Check product stock rules
        require(products[product_id].init, 
                "Product unavailable");
        require(quantity > 0, 
                "Quantity chosen must be more than zero");
        require(products[product_id].stock >= quantity, 
                "Not enough stock");
        // Check if location is valid according to rules
        require(isValidLocation(orderseq, chosen_location),
                "Location is not valid for this buyer");

        uint order_total = products[product_id].price * quantity;
        // Init shipment and storei t 
        Shipment memory order_shipment = Shipment(shipmentseq, orderseq, address(0), buyer.addr, 
                                          calculateShippingFee(chosen_location), calculateCourierFee(quantity),
                                          0, 0, 0,
                                          chosen_location, getDeliveryType(), ShipmentStatus.PENDING, true);
        shipments[shipmentseq] = order_shipment;

        // Store order in s.c., assign initialised shipment with no courier
        orders[orderseq] = Order(orderseq, buyer.addr, product_id, quantity, order_total, order_shipment, 
                                 DisputeReason.NONE, false, false, 
                                 OrderStatus.PENDING, true);

        emit OrderSent(orderseq, product_id, quantity, buyer.addr);
        orderseq++;
        shipmentseq++;
    }

    // (2.1) Seller confirms order and non-courier payouts are assigned from the escrow balance
    function confirmOrder(uint product_id, uint order_id) public {
        require(msg.sender == seller.addr);

        Order storage o = orders[order_id];
        require(o.init, "Order does not exist");
        require(o.status == OrderStatus.PENDING, "Order not pending");
        require(o.product_id == product_id, "Incorrect product");

        uint invoice_id = orderInvoiceId[order_id];
        Invoice storage invoice = invoices[invoice_id];

        require(invoice.init, "Invoice does not exist");
        require(invoice.order_id == order_id, "Incorrect invoice");
        require(invoice.status == InvoiceStatus.PAID, "Order has not been paid");
        
        // Reallocate payments to payouts
        uint seller_amount = o.total + o.order_shipment.total;
        uint courier_amount = o.order_shipment.courier_fee;
        require(orderEscrow[order_id] == seller_amount + courier_amount,
                "Incorrect escrow balance");
        
        // Now confirm, stock, payout and state changes
        products[product_id].stock -= o.quantity;

        // Courier not assigned yet, just transfer order total and shipment price
        payouts[seller.addr] += seller_amount;
        orderEscrow[order_id] -= seller_amount;

        o.status = OrderStatus.CONFIRMED;

        emit OrderConfirmed(order_id);
    }

    // (3) Seller sends invoice
    function sendInvoice(uint order_id) public {
        require(msg.sender == seller.addr);

        // Order must be valid and confirmed
        require(orders[order_id].init,
                "Order does not exist");
        require(orders[order_id].status == OrderStatus.PENDING,
                "Order not pending");
        

        // Calculate order total + courier fee + shipping fee
        uint courier_fee = orders[order_id].order_shipment.courier_fee;
        uint shipping_fee = orders[order_id].order_shipment.total;

        uint invoice_total = orders[order_id].total + courier_fee + shipping_fee;

        invoices[invoiceseq] = Invoice(invoiceseq, order_id, invoice_total, block.timestamp, block.timestamp + 1 days,
                                       InvoiceStatus.UNPAID, true);
        orderInvoiceId[order_id] = invoiceseq;

        emit InvoiceSent(invoiceseq, order_id, buyer.addr);
        invoiceseq++;
    }
    // (3.1*) Buyer cancels unconfirmed order
    function cancelUnconfirmedOrder(uint order_id) external onlyBuyer {
        Order storage o = orders[order_id];

        require(o.init, 
                "Order does not exist");
        require(o.buyer_addr == msg.sender, 
                "Not your order");
        require(o.status == OrderStatus.PENDING,
                "Order is not pending");

        uint invoice_id = orderInvoiceId[order_id];
        Invoice storage invoice = invoices[invoice_id];

        require(invoice.init, "Invoice does not exist");
        require(invoice.status == InvoiceStatus.PAID,
                "Invoice has not been paid");

        uint full_refund = orderEscrow[order_id];
        require(full_refund == invoice.total,
                "Incorrect refund amount");

        o.status = OrderStatus.CANCELLED;
        invoice.status = InvoiceStatus.CANCELLED;
        orderEscrow[order_id] = 0;

        // Refund buyer
        (bool success, ) = payable(msg.sender).call{value: full_refund}("");

        require(success, 
                "Refund transfer failed");

        emit OrderCancelled(order_id, msg.sender, full_refund);
    }

    // (3.1) Buyer pays invoice -> payment is held
    function payInvoice(uint invoice_id) payable public {
        require(msg.sender == buyer.addr,
                "msg.sender must be buyer");
        require(invoices[invoice_id].init,
                "Invoice does not exist");
        require(msg.value == invoices[invoice_id].total,
                "Incorrect amount");
        require(invoices[invoice_id].status == InvoiceStatus.UNPAID,
                "Invoice already paid or unavailable");

        uint order_id = invoices[invoice_id].order_id;
        require(orders[order_id].status == OrderStatus.PENDING,
                "Order is not pending");
        require(orderInvoiceId[order_id] == invoice_id,
                "Invoice does not belong to this order");

        invoices[invoice_id].status = InvoiceStatus.PAID;
        orderEscrow[order_id] += msg.value;

        emit InvoicePaid(invoice_id, msg.value, buyer.addr);
    }

    // (5) Seller lists Courier job
    function listJob(uint shipment_id, uint order_id) public onlySeller {
        require(shipments[shipment_id].init, "Shipment does not exist");
        require(orders[order_id].init, "Order does not exist");
        require(orders[order_id].status == OrderStatus.CONFIRMED,
                "Order is not confirmed");
        require(shipments[shipment_id].order_id == order_id,
                "Incorrect shipment");

        require(shipments[shipment_id].status == ShipmentStatus.PENDING,
                "Shipment is not pending");
        
        shipments[shipment_id].status = ShipmentStatus.LISTED;

        // Await Courier's response here
        emit JobListed(shipment_id);
    }

    // (5.1) Courier claims job (if is elligible) and is assigned to a shipment, plus escrow transferred to courier payout
    function assignCourier(uint shipment_id) public {
        Shipment storage s = shipments[shipment_id];

        require(s.init, "Shipment does not exist");
        require(s.status == ShipmentStatus.LISTED, "Job unavailable");

        // Find which courier is calling
        uint courier_id = courier_ids[msg.sender];

        require(couriers[courier_id].init, 
                "Courier not registered or caller is not courier");
        require(couriers[courier_id].addr == msg.sender,
                "Caller is not this courier");
        // Check CourierElligibility
        require(isElligibleCourier(courier_id),
                "Courier not elligible");

        uint order_id = s.order_id;
        uint courier_fee = s.courier_fee;

        require(orders[order_id].status == OrderStatus.CONFIRMED,
                "Order is not confirmed");
        require(orderEscrow[order_id] == courier_fee,
                "Incorrect courier escrow");

        // Assign the courier and change shipment status, plus update shipment in order
        s.courier_addr = msg.sender;
        s.status = ShipmentStatus.ASSIGNED;
        orders[order_id].order_shipment.courier_addr = msg.sender;
        orders[order_id].order_shipment.status = ShipmentStatus.ASSIGNED;

        payouts[msg.sender] += courier_fee;
        orderEscrow[order_id] = 0;

        emit JobClaimed(shipment_id);
    }

    // (5.2) Courier begins delivery of shipment, notification to buyer
    function beginDelivery(uint shipment_id) public {
        require(msg.sender == shipments[shipment_id].courier_addr,
                "Only Courier");
        require(shipments[shipment_id].status == ShipmentStatus.ASSIGNED,
                "Shipment is not assigned");
        
        // Change shipment state and ship out timestamp
        shipments[shipment_id].out_timestamp = block.timestamp;
        shipments[shipment_id].status = ShipmentStatus.DELIVERING;

        emit DeliveryBegin(shipment_id, block.timestamp);
    }

    // (6) Courier completes delivery (drops off shipment at location)
    function completeDelivery(uint shipment_id, uint order_id) public {
        require(msg.sender == shipments[shipment_id].courier_addr,
                "Only Courier");
        require(shipments[shipment_id].status == ShipmentStatus.DELIVERING,
                "Shipment delivery has not been started");   
        
        // Change shipment state and drop off timestamp
        shipments[shipment_id].drop_timestamp = block.timestamp;
        shipments[shipment_id].status = ShipmentStatus.DELIVERED;
        
        uint time_passed = shipments[shipment_id].drop_timestamp - shipments[shipment_id].out_timestamp;

        emit DeliveryComplete(shipment_id, order_id,
                              shipments[shipment_id].out_timestamp, shipments[shipment_id].drop_timestamp, time_passed);
    }

    // (7) Buyer receives the shipment
    function claimDelivery(uint shipment_id, uint order_id) public {
        require(msg.sender == buyer.addr,
                "Only buyer");
        require(shipments[shipment_id].status == ShipmentStatus.DELIVERED,
                "Shipment not delivered");
        
        orders[order_id].status = OrderStatus.DELIVERED;

        emit DeliveryReceived(order_id, buyer.addr);
    }

    // (7.1) Seller confirms order completion
    function completeOrder(uint order_id) public {
        require(msg.sender == seller.addr,
                "Only seller");
        require(orders[order_id].status == OrderStatus.DELIVERED,
                "Order not yet received by buyer");

        orders[order_id].status = OrderStatus.COMPLETE;

        emit OrderComplete(order_id, buyer.addr);
    }

    // (8.) Release payment for one user BY WITHDRAWAL
    function releasePayment(uint order_id) external notDisputed(order_id){
        require(orders[order_id].init,
                "Order does not exist");
        require(orders[order_id].status == OrderStatus.COMPLETE,
                "Order has not been received"); // delivered and received
        // Payment has to not be released yet for this user
        require(!orderPaidOut[order_id][msg.sender],
                "Order has already been paid out by this user");

        uint256 amount = payouts[msg.sender];
        require(amount > 0, 
                "No payout available");

        // Reentrancy 
        orderPaidOut[order_id][msg.sender] = true;
        payouts[msg.sender] = 0;

        // Transfer eth
        (bool success, ) = payable(msg.sender).call{value: amount}("");
        require(success, 
                "Payment transfer failed");

        emit PaymentReleased(msg.sender, amount);
    }

    /// Dispute handling

    // Buyer opens dispute
    function disputeOrder(uint order_id, DisputeReason reason) external onlyBuyer {
        require(orders[order_id].status != OrderStatus.DISPUTED,
                "Already disputed");
        require(orders[order_id].init, 
                "Order does not exist");
        require(orders[order_id].order_shipment.courier_addr != address(0),
                "Courier not assigned");

        orders[order_id].status = OrderStatus.DISPUTED;
        uint shipment_id = orders[order_id].order_shipment.shipment_id;

        disputes[disputeseq] = Dispute(disputeseq, order_id, shipment_id, 
                                        DisputeType.NONE, reason, DisputeStatus.OPEN,
                                        "", "", false, true);

        emit DisputeOpen(order_id, buyer.addr, reason);
        disputeseq++;
    }

    // Finds the dispute type, initiates either automatic or manual resolution
    function reviewDispute(uint dispute_id) public {
        require(disputes[dispute_id].init, 
                "Dispute does not exist");
        require(disputes[dispute_id].status == DisputeStatus.OPEN, 
                "Dispute is not open");

        Dispute storage d = disputes[dispute_id];

        // Assign dispute type
        if(d.reason == DisputeReason.NOT_DELIVERED){ // full refund, deduct courierpay
            d.disputeType = DisputeType.AUTOMATIC; 
        }
        else if(d.reason == DisputeReason.CANCEL_REQUEST){ // full or partial refund 
            d.disputeType = DisputeType.AUTOMATIC; 
        }
        else if(d.reason == DisputeReason.OTHER
                || d.reason == DisputeReason.DAMAGED // full refund
                || d.reason == DisputeReason.WRONG_PRODUCT) // full refund
                {
            d.disputeType = DisputeType.MANUAL; 
        }
        // Go to resolution logic
        if (d.disputeType == DisputeType.AUTOMATIC) {
            // Apply automatic resolve rules
            resolveAutomaticDispute(dispute_id);
        }
        else {
            d.status = DisputeStatus.UNDER_REVIEW;
            // Call resolveManualDispute()
        }
    }

    // Manages payouts for all types of automatic disputes
    // Only works if the important payouts have been distributed correctly, otherwise breaks
    function resolveAutomaticDispute(uint dispute_id) internal {
        Dispute storage d = disputes[dispute_id];

        require(d.status == DisputeStatus.OPEN,
            "Dispute not open"
        );

        uint order_id = d.order_id;
        address buyer_addr = orders[order_id].buyer_addr;
        address courier_addr = orders[order_id].order_shipment.courier_addr;

        // Courier fee
        uint courier_fee_refund = orders[order_id].order_shipment.courier_fee;
        // Order total + shipping fee
        uint seller_fees_refund = orders[order_id].total + orders[order_id].order_shipment.total;

        // Fault is courier's, Full refund
        if (d.reason == DisputeReason.NOT_DELIVERED) {
            // Courier -> Buyer
            distributePayout(courier_addr, buyer_addr, int256(courier_fee_refund));
            
            // Seller -> Buyer
            distributePayout(seller.addr, buyer_addr, int256(seller_fees_refund));
        } 

        // // Fault is seller's, Full refund
        // else if (d.reason == DisputeReason.DAMAGED || d.reason == DisputeReason.WRONG_PRODUCT) {
        //     // Order total + shipping fee
        //     uint seller_refund = orders[order_id].total + orders[order_id].order_shipment.total;
        //     // Courier fee
        //     uint courier_refund = orders[order_id].order_shipment.courier_fee;

        //     // Seller -> Buyer
        //     distributePayout(fault_addr, buyer_addr, int256(seller_refund));
        //     // Courier -> Buyer
        //     distributePayout(, buyer_addr, int256(seller_refund));
        // }

        // Fault is seller's
        else if (d.reason == DisputeReason.CANCEL_REQUEST) {
            // If shipment status is delivering or ASSIGNED, DELIVERING, buyer_refund is 
            // DELIVERING, DELIVERED, then buyer gets refunded order total, but seller keeps shipment fee, courier keeps courier fee
            // Otherwise, buyer gets full refund

            // Delivery started/in process/done - shipment fee not refunded
            if(orders[order_id].order_shipment.status == ShipmentStatus.ASSIGNED
               || orders[order_id].order_shipment.status == ShipmentStatus.DELIVERING
               || orders[order_id].order_shipment.status == ShipmentStatus.DELIVERED)
               {
                // Order total
                uint order_total_refund = orders[order_id].total;

                // Seller -> Buyer
                distributePayout(seller.addr, buyer_addr, int256(order_total_refund));
               }
               // Full refund otherwise
            else{
                // Seller -> Buyer
                distributePayout(seller.addr, buyer_addr, int256(seller_fees_refund));

                // Courier -> Buyer
                distributePayout(courier_addr, buyer_addr, int256(courier_fee_refund));
            }
        }

        d.status = DisputeStatus.RESOLVED;
        
        emit DisputeResolved(dispute_id, d.reason);
    }

    // Seller chooses to approve or deny refund based on additional info, images, sent by the buyer
    function resolveManualDispute(uint dispute_id, bool approveRefund) external {
        require(msg.sender == seller.addr, 
                "Only seller");

        Dispute storage d = disputes[dispute_id];

        require(d.init, 
                "Dispute does not exist");
        require(d.status == DisputeStatus.UNDER_REVIEW,
                "Dispute is not under review");
        require(bytes(d.additionalInfo).length > 0,
                "Buyer has not submitted additional information");

        uint order_id = d.order_id;
        address buyer_addr = orders[order_id].buyer_addr;

        // Full refund
        if (approveRefund) {
            uint seller_fees_refund = orders[order_id].total + orders[order_id].order_shipment.total;
            uint courier_fee_refund = orders[order_id].order_shipment.courier_fee;
            // Seller -> Buyer
            distributePayout(seller.addr,buyer_addr,int256(seller_fees_refund));
            // Courier -> Buyer
            distributePayout(orders[order_id].order_shipment.courier_addr,buyer_addr,int256(courier_fee_refund));
        }

        d.status = DisputeStatus.RESOLVED;

        emit DisputeResolved(dispute_id, d.reason);
    }
}