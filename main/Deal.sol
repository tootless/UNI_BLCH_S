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

    // Freeze payouts when dispute is open
    bool public payoutsFrozen = false;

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
    // Changes OrderStatus to COMPLETE
    event OrderComplete(uint indexed order_id, address buyer);
    // Changes InvoiceStatus to UNPAID
    event InvoiceSent(uint indexed invoice_id, uint indexed order_id, address buyer);
    // Changes InvoiceStatus to PAID
    event InvoicePaid(uint indexed invoice_id, uint amount, address buyer);
    // Associates Order with Shipment
    // Changes ShipmentStatus to CREATED
    event ShipmentCreated(uint indexed shipment_id, uint indexed order_id);
    event JobListed(uint indexed shipment_id);
    event JobClaimed(uint indexed shipment_id);
    event DeliveryTransit(uint indexed shipment_id, uint out_timestamp);
    event DeliveryComplete(uint indexed shipment_id, uint indexed order_id, uint out_timestamp, uint drop_timestamp, uint time_passed);
    event DeliveryReceived(uint indexed order_id, address buyer);
    event PaymentReleased(address indexed receiver, uint amount);

    event DisputeOpen(uint indexed order_id, address indexed buyer, DisputeReason reason);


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
        CUSTOM_LOC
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
        string disputeReason;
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
        // Contract resolves
        AUTOMATIC,
        // Seller reviews
        MANUAL
    }

    // Some predefined reasons for dispute - this allows for sorting into manual and automatic
    enum DisputeReason {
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
        // Address of the faulty party, e.g. if it's courier fault, this will be courier address
        address fault_addr;

        bool init;
    }   
    
    // Store relevant data - this part is designed for later versions, at the moment only saves one point of data per structure
    mapping(uint => Order) orders;
    mapping(uint => Invoice) invoices;
    mapping(uint => Product) products;
    mapping(uint => Shipment) shipments;
    mapping(uint => Dispute) disputes;

    // Store all courier profiles
    mapping(uint => Courier) couriers;
    // This is used to find specific courier by address, e.g. msg.sender
    mapping(address => uint) courier_ids;

    // Store all payouts (they show where the wei that s.c. holds has to go -> people usually call this balances)
    mapping(address => uint) payouts;

    // Store all parcel box locations
    

    // Sequences aka ids
    uint orderseq;
    uint invoiceseq;
    uint productseq;
    uint shipmentseq;
    uint disputeseq;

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
    
    // Adds/removes payout for receiver and removes/adds for sender
    // Checks contract balance
    // Amount can be negative
    // Amount must be converted to (int256) when using function, payouts are uint as well so no worries
    function distributePayout(address sender_addr, address receiver_addr, int256 amount) internal {
        require(payouts[receiver_addr] >= uint(-amount), 
                "Insufficient receiver balance");

        // Sender -> receiver
        if (amount > 0) {
            uint256 value = uint256(amount);
            require(contract_addr.balance >= value,
                    "Insufficient contract balance");
            require(payouts[sender_addr] >= value,
                    "Insufficient sender balance");

            payouts[sender_addr] -= value;
            payouts[receiver_addr] += value;
        }
        // Receiver -> sender
        else if (amount < 0) {
            uint256 value = uint256(-amount);
            require(contract_addr.balance >= value,
                    "Insufficient contract balance");
            require(payouts[receiver_addr] >= value,
                    "Insufficient receiver payout");

            payouts[receiver_addr] -= value;
            payouts[sender_addr] += value;
        }
    }

    // Calculates Courier fee in wei
    // Courier fee is the exact extra pay (on top of general fare and difficulty, eventually) the Courier will get and seller will pay
    function calculateCourierFee(uint order_quantity) public view returns (uint){
        // <= 20 order quantity
        uint b2c_fee = 500;
        // > 20 order quantity
        uint b2b_fee = 1000;

        return (order_quantity <= 20 ? b2c_fee : b2b_fee);
    }

    // Calculates Shipping fee in wei
    // Shipping fee is the pay the seller will get and buyer must pay
    // Based on buyer type and location
    function calculateShippingFee(Location chosen_location) public view returns (uint){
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
    function isValidLocation(uint order_id, Location chosen_location) internal view returns (bool) {


        return false;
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

        productseq++;
        emit ProductListed(productseq, product_name, product_stock, product_price);
    }
    
    // (2) Buyer places an order, initialises new shipment
    function sendOrder(uint product_id, uint quantity, Location chosen_location) view public {
        require(msg.sender == buyer.addr,
                "Only buyer can place order");
        // Check if location is valid according to rules
        require(isValidLocation(orderseq, chosen_location),
                "Location is not valid for this buyer");

        uint order_total = products[product_id].price * quantity;

        // Store order in s.c., assign initialised shipment with no courier
        orders[orderseq] = Order(orderseq, buyer.addr, product_id, quantity, order_total,
                                 Shipment(shipmentseq, orderseq, address(0), buyer.addr, 
                                          calculateShippingFee(chosen_location), calculateCourierFee(quantity),
                                          0, 0, 0,
                                          chosen_location, ShipmentStatus.PENDING, true));
        orderseq++;
        shipmentseq++;

        emit OrderSent(orderseq, product_id, quantity, buyer.addr);
    }

    // (2.1) Seller confirms order, serves as a notification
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

    // (3) Seller sends invoice
    function sendInvoice(uint order_id) public {
        require(msg.sender == seller.addr);

        // Order must be valid and confirmed
        require(orders[order_id].init,
                "Order does not exist");
        require(orders[order_id].status == OrderStatus.CONFIRMED,
                "Order not confirmed");

        // Calculate order total + courier fee + shipping fee
        uint courier_fee = orders[order_id].order_shipment.courier_fee;
        uint shipping_fee = orders[order_id].order_shipment.total;

        uint invoice_total = orders[order_id].total + courier_fee + shipping_fee;

        invoices[invoiceseq] = Invoice(invoiceseq, order_id, invoice_total, block.timestamp, block.timestamp + 1 days,
                                       InvoiceStatus.UNPAID, true);

        invoiceseq++;
        emit InvoiceSent(invoiceseq, order_id, buyer.addr);
    }

    // (3.1) Buyer pays invoice -> payment is held by s.c. balance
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

        emit InvoicePaid(invoice_id, msg.value, buyer.addr);
    }

    // (5) Seller lists Courier job
    function listJob(uint shipment_id, uint order_id) view public {
        require(msg.sender == seller.addr, 
                "Only seller");
        require(shipments[shipment_id].init, 
                "Shipment does not exist");
        
        shipments[shipment_id].status = ShipmentStatus.LISTED;
        shipments[shipment_id].order_id = order_id;
        // Await Courier's response here
        emit JobListed(shipment_id);
    }

    // (5.1) Courier claims job (if is elligible) and is assigned to a shipment
    function assignCourier(uint shipment_id) view public {
        require(shipments[shipment_id].status == ShipmentStatus.LISTED,
                "Job unavailable");
        // Find which courier is calling
        uint courier_id = courier_ids[msg.sender];

        require(couriers[courier_id].init, 
                "Courier not registered or caller is not courier");
        // Check CourierElligibility
        require(isElligibleCourier(courier_id),
                "Courier not elligible");

        // Assign the courier, prices and change shipment status
        shipments[shipment_id].courier_addr = couriers[courier_id].addr;
        shipments[shipment_id].status = ShipmentStatus.ASSIGNED;
        shipments[shipment_id].total = calculateShippingFee();
        shipments[shipment_id].courier_fee = calculateCourierFee()


        emit JobClaimed(shipment_id);
    }

    // (5.2) Courier begins delivery of shipment, notification to buyer
    function beginDelivery(uint shipment_id) view public {
        require(msg.sender == shipments[shipment_id].courier_addr,
                "Only Courier");
        require(shipments[shipment_id].status == ShipmentStatus.ASSIGNED,
                "Shipment is not assigned");
        
        // Change shipment state and ship out timestamp
        shipments[shipment_id].out_timestamp = block.timestamp;
        shipments[shipment_id].status = ShipmentStatus.DELIVERING;

        emit DeliveryTransit(shipment_id);
    }

    // (6) Courier completes delivery (drops off shipment at location)
    function completeDelivery(uint shipment_id, uint order_id) view public {
        require(msg.sender == shipments[shipment_id].courier_addr,
                "Only Courier");
        require(shipments[shipment_id].status == ShipmentStatus.DELIVERING,
                "Shipment delivery has not been started");   
        
        // Change shipment state and drop off timestamp
        shipments[shipment_id].drop_timestamp = block.timestamp;
        shipments[shipment_id].status = ShipmentStatus.DELIVERED;
        
        uint time_passed = shipments[shipment_id].drop_timestamp - shipments[shipment_id].out_timestamp;

        emit DeliveryComplete(shipment_id, order_id, out_timestamp, drop_timestamp, time_passed);
    }

    // (7) Buyer receives the shipment
    function claimDelivery(uint shipment_id, uint order_id) view 
    public {
        require(msg.sender == buyer.addr,
                "Only buyer");
        require(shipments[shipment_id].status == ShipmentStatus.DELIVERED,
                "Shipment not delivered");
        
        orders[order_id].status = OrderStatus.CONFIRMED;

        // Hold payout buyer-seller for successful delivery completion
        // Shipment fee
        uint seller_payout = shipments[shipment_id].total;
        distributePayout(msg.sender, seller.addr, seller_payout);

        // Hold payout buyer-courier for successful delivery completion
        // Courier fee
        distributePayout(msg.sender, shipments[shipment_id].courier_addr, (int256)calculateCourierFee(order_id));

        emit DeliveryReceived(order_id, buyer.addr);
    }

    // (7.1) Seller confirms order completion
    function completeOrder(uint order_id) public {
        require(msg.sender == seller.addr,
                "Only seller");
        require(orders[order_id].status == OrderStatus.CONFIRMED,
                "Order not yet received by buyer");

        orders[order_id].status = OrderStatus.COMPLETE;

        // Hold payout buyer-seller for successful order completion
        // Order total
        uint seller_payout = orders[order_id].total;
        distributePayout(buyer.addr, msg.sender, seller_payout);

        emit OrderComplete(order_id, buyer.addr);
    }

    // (8. and after dispute) Release payment for one user BY WITHDRAWAL
    function releasePayment(uint order_id) external notDisputed(order_id){
        require(orders[order_id].init,
                "Order does not exist");
        require(orders[order_id].status == OrderStatus.COMPLETE,
                "Order has not been received"); // delivered and received
        // Payment has to not be released yet
        require(!orders[order_id].paid_out,
                "Order has already been paid out");

        uint256 amount = payouts[msg.sender];
        require(amount > 0, 
                "No payout available");
        // Reentrancy 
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

        orders[order_id].status = OrderStatus.DISPUTED;

        disputes[disputeseq] = Dispute(disputeseq, order_id, shipment_id, 
                                        DisputeType.NONE, reason, DisputeStatus.OPEN,
                                        address(0), true);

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
            // courier addr
            d.fault_addr =  orders[disputes[dispute_id].order_id].order_shipment.courier_addr;
        }
        else if(d.reason == DisputeReason.DAMAGED // full refund
             || d.reason == DisputeReason.WRONG_PRODUCT // full refund
             || d.reason == DisputeReason.CANCEL_REQUEST) // full or partial refund
            { 
            d.disputeType = DisputeType.AUTOMATIC; 
            d.fault_addr = seller.addr;
        }
        else if(d.reason == DisputeReason.OTHER){
            d.disputeType = DisputeType.MANUAL; 
            d.fault_addr = address(0);
        }
        
        // Go to resolution logic
        if (disputes[dispute_id].disputeType == DisputeType.AUTOMATIC) {
            // Apply automatic resolve rules
            resolveAutomaticDispute(dispute_id, fault_addr);
        }
        else {
            // Initiate manual review and then resolution by seller
            disputes[dispute_id].status = DisputeStatus.UNDER_REVIEW;
            resolveManualDispute(dispute_id);
        }
    }

    // Manages payouts for all types of automatic disputes
    // Only works if the important payouts have been distributed correctly
    function resolveAutomaticDispute(uint dispute_id) internal {
        require(disputes[dispute_id].status == DisputeStatus.OPEN,
            "Dispute not open"
        );

        Dispute storage d = disputes[dispute_id];

        uint order_id = d.order_id;
        address buyer_addr = orders[order_id].buyer_addr;
        address fault_addr = d.fault_addr;

        // Fault is courier's
        if (d.reason == DisputeReason.NOT_DELIVERED) {
            // Courier fee
            uint courier_refund = orders[order_id].order_shipment.courier_fee;
            // Order total + shipping fee
            uint seller_refund = orders[order_id].total + orders[order_id].order_shipment.total

            // Courier -> Buyer
            distributePayout(fault_addr, buyer_addr, (int256)courier_refund);
            
            // Seller -> Buyer
            distributePayout(seller.addr, buyer_addr, (int256)seller_refund);
        } 
        // Fault is seller's
        else if (d.reason == DisputeReason.DAMAGED || d.reason == DisputeReason.WRONG_PRODUCT) {
            // Order total + courier fee + shipping fee
            uint seller_refund = orders[order_id].total + orders[order_id].order_shipment.courier_fee + orders[order_id].order_shipment.total;

            // Seller -> Buyer
            distributePayout(fault_addr, buyer_addr, (int256)seller_refund);
        }
        // Fault is seller's
        else if (d.reason == DisputeReason.CANCEL_REQUEST) {
            // If shipment status is delivering or ASSIGNED, DELIVERING, buyer_refund is 
            // DELIVERING, DELIVERED, then buyer gets refunded order total, but seller keeps courier fee
            // Otherwise, buyer gets full refund

            // Delivery started/in process/done - shipment fee not refunded
            if(orders[order_id].order_shipment.status == ShipmentStatus.ASSIGNED
               || orders[order_id].order_shipment.status == ShipmentStatus.DELIVERING
               || orders[order_id].order_shipment.status == ShipmentStatus.DELIVERED)
               {
                // Order total + courier fee
                uint buyer_refund = orders[order_id].total + orders[order_id].order_shipment.courier_fee;

                // Seller -> Buyer
                distributePayout(fault_addr, buyer_addr, (int256)buyer_refund);
               }
            else{
                // Order total + courier fee + shipment_fee
                uint buyer_refund = orders[order_id].total + orders[order_id].order_shipment.courier_fee + orders[order_id].order_shipment.total;

                // Seller -> Buyer
                distributePayout(fault_addr, buyer_addr, (int256)buyer_refund);
            }
        }

        // Save and reset dispute fields
        DisputeReason reason = d.reason;
        address fault_addr = d.fault_addr;

        dispute.status = DisputeStatus.RESOLVED;
        dispute.fault_addr = address(0);

        emit DisputeResolved(dispute_id, reason, fault_addr, false);
    }

    function resolveManualDispute(uint dispute_id) external onlySeller {
        require(disputes[dispute_id].status == DisputeStatus.UNDER_REVIEW,
                "Dispute not under review");
        require(msg.sender == seller.addr,
                "Only seller");

        if (buyerAtFault) {
            
        } 
        else {
            // Refund buyer
        }

        d.
        d.status = DisputeStatus.RESOLVED;

        emit DisputeResolved(dispute_id, d.reason, d.fault_addr, false);
    }
}
