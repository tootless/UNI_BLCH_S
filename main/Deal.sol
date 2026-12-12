//SPDX-License-Identifier: UNLICENCE (this means anyone can do whatever they want with it)
pragma solidity ^0.9.0;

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

    // Changes statuses of: ... to cancel state
    // Initiates refund
    event OrderCancelled();
    // Full refund to buyer
    event BuyerRefunded();
    
    // For every listProduct()
    event ProductListed(uint indexed product_id, string name, uint stock, uint price);
    // Changes OrderStatus to PENDING
    event OrderSent(uint indexed order_id, uint indexed product_id, uint quantity, address buyer);
    // Changes OrderStatus to CONFIRMED
    event OrderConfirmed(uint indexed order_id);
    // Changes InvoiceStatus to UNPAID
    event InvoiceSent(uint indexed invoice_id, uint indexed order_id, address buyer);
    // Changes InvoiceStatus to PAID
    event InvoicePaid(uint indexed invoice_id, uint amount, address buyer);
    // Associates Order with Shipment
    // Changes ShipmentStatus to CREATED
    event ShipmentCreated(uint indexed shipment_id, uint indexed order_id);
    event JobListed(uint indexed shipment_id);
    event JobClaimed(uint indexed shipment_id);
    event Delivered();

/// Data

    struct Seller {
        address addr;
        string name;
        // Money that is owed to user
        uint payout;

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
        // Money that is owed to user
        uint payout;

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
        // Money that is owed to user
        uint payout;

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
    struct Location {
        uint x;
        uint y;
    }

    // Enum of possible statuses of Shipment
    enum ShipmentStatus {
        // Shipment is created, order is assigned
        CREATED,
        // Open to be claimed by courier
        LISTED,
        // Job claime by Courier
        ASSIGNED,

        // Transit state?
        
        // Available for pick-up by buyer
        DELIVERED,
        // Received by Buyer
        RECEIVED
    }

    // Shipment of order(s). Can contain only one order for v0.1
    // Shipment is carried out by Seller-assigned Courier
    struct Shipment {
        uint shipment_id;
        // Order in shipment. Later versions turn this into array
        uint order_id;
        address courier_addr;
        address buyer;
        // Price of shipping. Based on BuyerType
        uint total;
        // Date of ship out
        uint ship_datetime;
        // Date of drop off
        uint drop_datetime;
        // Final deadline of order pickup - for b2b it is the pickup datetime of the current cycle (e.g. 'day (1, 2 or 3), time xx:xx')
        uint deadline_datetime;
        // Location
        //Location drop_location;

        ShipmentStatus status;
        bool init;
    }

    // Enum of possible statuses of Order
    enum OrderStatus {
        PENDING,
        CONFIRMED,
        COMPLETE,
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
        // Price of order + courier fee
        uint total;
        uint creation_datetime;
        // 1 day from creation datetime
        uint payment_deadline;

        InvoiceStatus status;
        bool init;
    }

    // Store relevant data - this part is designed for later versions
    mapping(uint => Order) orders;
    mapping(uint => Invoice) invoices;
    mapping(uint => Product) products;
    mapping(uint => Shipment) shipments;

    // Store all courier profiles
    mapping(uint => Courier) couriers;
    // This is used to find specific courier by address, e.g. msg.sender
    mapping(address => uint) courier_ids;

    // Sequences aka ids
    uint orderseq;
    uint invoiceseq;
    uint productseq;
    uint shipmentseq;

/// Other functions

    function registerBuyer() public {

    }

    function registerCourier() public {

    }

    // Safely transfers wei to receiver from sender
    // MUST DO (msg.sender struct).payout = 0 AFTER USE
    function safe_transfer(address payable receiver_addr, uint amount) internal{
        require(receiver_addr != address(0), "Invalid receiver");
        require(msg.sender != receiver_addr, "Receiver and sender cannot be the same");

        // Check held balance
        require(contract_addr.balance >= amount, "Not enough balance");

        // Do payment transfer and catch failure
        (bool success, ) = payable(receiver_addr).call{value: amount}("");
        require(success, "Transfer failed");
    }

    // Calculates Courier fee in wei
    // Courier fee is the exact extra pay (on top of general fare and difficulty, eventually) the Courier will get
    function calculateCourierFee(uint order_id) public view returns (uint){
        // <= 20 order quantity
        uint b2c_fee = 500; 
        // > 20 order quantity
        uint b2b_fee = 1000;

        return (orders[order_id].quantity <= 20 ? b2c_fee : b2b_fee);
    }

    // Calculates Shipping fee in wei
    // Shipping fee is the pay the seller will get
    function calculateShippingFee() public view returns (uint){
        uint b2c_fee = 1500; 
        uint b2b_fee = 2500;

        return (buyer.buyer_type == BuyerType.B2C ? b2c_fee : b2b_fee);
    }

    // Checks if courier is elligible (B2B -> B2C and B2B orders, B2C -> only B2C orders)
    // Called by Courier ONLY, it is not checked in this function
    function isElligible(uint courier_id) internal view returns (bool){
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

    // Adds or removes payout from receiving party (payout_addr)
    function managePayout(address payout_addr) internal {

    }

/// Sequence functions, markings "(1)", "(2)", ... represent the sequence of order fulfillment flow

    // C-tor of S.C.
    // Initialise with 0 payout (owed money)
    // buyerType "B2C" or "B2B"
    constructor(address buyerAddr, BuyerType buyerType){
        // Seller is owner of contract
        seller = Seller(msg.sender, "Seller", 0, true);
        buyer = Buyer(buyerAddr, "Buyer", 0, buyerType, true);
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
    
    // (2) Buyer places an order
    function sendOrder(uint product_id, uint quantity) public {
        require(msg.sender == buyer.addr,
                "Only buyer can place order");

        // Store order in s.c.
        orders[orderseq] = Order(orderseq, buyer.addr, product_id, quantity, 0,
                                 OrderStatus.PENDING, true);
        
        emit OrderSent(orderseq, product_id, quantity, buyer.addr);
        orderseq++;
    }

    // (2.1) Seller confirms order
    function confirmOrder(uint product_id, uint order_id) public {
        require(msg.sender == seller.addr);

        // Check product stock rules
        require(products[product_id].init, 
                "Product unavailable");
        require(orders[order_id].quantity > 0, 
                "Quantity chosen must be more than zero");
        require(products[product_id].stock >= orders[order_id].quantity, 
                "Not enough stock");

        // Order must be valid and pending
        require(orders[order_id].init);
        require(orders[order_id].status == OrderStatus.PENDING);

        orders[order_id].status = OrderStatus.CONFIRMED;

        emit OrderConfirmed(order_id);
    }

    // (3) Seller intiates invoice
    function sendInvoice(uint order_id) public {
        require(msg.sender == seller.addr);

        // Order must be valid and confirmed
        require(orders[order_id].init,
                "Order does not exist");
        require(orders[order_id].status == OrderStatus.CONFIRMED,
                "Order not confirmed");

        // Calculate total + courier fee based on specification (v1.0: quantity of order)
        uint invoice_total = orders[order_id].total + calculateCourierFee(order_id);

        invoices[invoiceseq] = Invoice(invoiceseq, order_id, invoice_total, block.timestamp, block.timestamp + 1 days,
                                       InvoiceStatus.UNPAID, true);

        emit InvoiceSent(invoiceseq, order_id, buyer.addr);
        invoiceseq++;
    }

    // (3.1) Buyer pays invoice -> payment is held by s.c.
    function payInvoice(uint invoice_id) payable public {
        require(msg.sender == buyer.addr,
                "msg.sender must be buyer");
        require(invoices[invoice_id].init,
                "Invoice does not exist");
        require(msg.value == invoices[invoice_id].total,
                "Incorrect amount");
        require(invoices[invoice_id].status == InvoiceStatus.UNPAID,
                "Invoice already paid or unavailable");

        invoices[invoice_id].status = InvoiceStatus.PAID;

        // Event confirms the invoice
        emit InvoicePaid(invoice_id, msg.value, buyer.addr);
    }

    // (4) Seller initiates shipment creation - no courier assigned
    function createShipment(uint order_id) public {
        require(msg.sender == seller.addr);
        
        // Create the shipment, no Courier means no price and no ship or deadline dates
        shipments[shipmentseq] = Shipment(shipmentseq, order_id, address(0), buyer.addr,
                                          calculateShippingFee(), 0, 0, 0, 
                                          ShipmentStatus.CREATED, true);

        emit ShipmentCreated(shipmentseq, order_id);
        shipmentseq++;
    }

    // (5) Seller lists Courier job
    function listJob(uint shipment_id) public {
        require(msg.sender == seller.addr, 
                "Only seller");
        require(orders[shipment_id].init, 
                "Shipment does not exist");
        
        shipments[shipment_id].status = ShipmentStatus.LISTED;
        // Await Courier's response here
        emit JobListed(shipment_id);
    }

    // (5.1) Courier claims job (if is elligible) and is assigned to a shipment
    function assignCourier(uint shipment_id) public {
        require(shipments[shipment_id].status == ShipmentStatus.LISTED,
                "Job unavailable");
        // Find which courier is calling
        uint courier_id = courier_ids[msg.sender];

        require(couriers[courier_id].init, 
                "Courier not registered");
        // Check CourierElligibility
        require(isElligible(courier_id),
                "Courier not elligible");

    // Assign the courier and change shipment status
    shipments[shipment_id].courier_addr = couriers[courier_id].addr;
    shipments[shipment_id].status = ShipmentStatus.ASSIGNED;

    // This begins the delivery immediately
    emit JobClaimed(shipment_id);
    }

    // can add BeginDelivery() with would just serve as a notification. Then ShipmentStatus.DELIVERING or TRANSIT or something

    // (6) Courier completes delivery (puts into location)
    function CompleteDelivery(uint shipment_id, uint order_id) public {

    }
}
