//SPDX-License-Identifier: UNLICENCE
pragma solidity ^0.9.0;

contract Deal {
/// Addresses

    // Seller, Buyer addresses (profiles)
    address public seller;
    address public buyer;

    // Address of ONE assigned courier (through job listing confirmation process)
    address public courier;

/// Events 

    // For every listProduct()
    event ProductListed(uint id, string name, uint stock, uint price);
    // For every sendOrder() 
    // order_id is unique, changes OrderStatus to PENDING
    event OrderSent(uint order_id, string product_name, uint quantity, address buyer);
    // Changes OrderStatus to CONFIRMED
    event OrderConfirmed(uint order_id);
    // Changes InvoiceStatus to PENDING
    event InvoiceSent(uint invoice_id);
    // Changes InvoiceStatus to PAID
    event InvoicePaid();
    event Delivered();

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

    // Part of Seller company, one courier for every shipment   
    struct Courier {
        address addr;
        uint saved_pay;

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

        bool init;
    }

    // Enum of possible statuses of Shipment
    enum ShipmentStatus {
        // Assigned when order is sent
        PENDING,
        // Began shipping
        CONFIRMED,
        // Claimed by Courier
        CLAIMED,
        // Available for pick-up by buyer
        DELIVERED,
        // Received by Buyer
        RECEIVED
    }

    // Shipment of order(s). Can contain only one type of item for v0.1
    // Shipment is carried out by Seller-assigned Courier
    struct Shipment {
        uint shipment_id;
        address courier;
        address buyer;
        uint price;
        // Date of ship out
        uint ship_datetime;
        // Final deadline of order pickup - for b2b it is the pickup datetime of the current cycle (e.g. 'day (1, 2 or 3), time xx:xx')
        uint deadline_datetime;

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
        string product_name;
        uint quantity;
        // Price of goods * quantity
        uint total;
        Shipment shipment;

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
        // Price of order + courier fee + service fee ?
        uint price;
        uint creation_datetime;
        uint payment_deadline;

        InvoiceStatus status;
        bool init;
    }

    // Store relevant data
    mapping(uint => Order) orders;
    mapping(uint => Invoice) invoices;
    mapping(uint => Product) products;
    
    mapping(address => uint) balances;

    // Sequences aka ids
    uint orderseq;
    uint invoiceseq;
    uint productseq;

/// Help functions

    // Safely pays an address 'amount' worth of wei
    function safe_transfer(address receiver_addr, uint amount) internal{
        require(receiver_addr != address(0), "Invalid receiver");
        require(balances[msg.sender] >= amount, "Not enough balance");

        // Do payment transfer and catch failure
        (bool success, ) = payable(receiver_addr).call{value: amount}("");
        require(success, "Transfer failed");
    }

/// Main functions, markings "(1)", "(2)", ... represent the sequence of order fulfillment flow

    // C-tor of S.C.
    constructor(address _buyer){
        // Seller is owner of contract
        seller = msg.sender;
        buyer = _buyer;
    }

    // (1) Seller lists a product
    function listProduct(string memory product_name, uint product_stock, uint product_price) public{
        require(msg.sender == seller);

        products[productseq] = Product(productseq, product_name, product_stock, product_price, true);

        emit ProductListed(productseq, product_name, product_stock, product_price);
        productseq++;
    }
    
    // (2) Buyer places an order
    function sendOrder(uint quantity, string memory product_name) public {
        require(msg.sender == buyer);

        // Store order - shipment nulled
        orders[orderseq] = Order(orderseq, product_name, quantity, 0, 
                                Shipment(0, address(0), address(0), 0, 0, 0, ShipmentStatus.PENDING, false), OrderStatus.PENDING, true);
        
        emit OrderSent(orderseq, product_name, quantity, buyer);
        orderseq++;
    }

    // (2.1) Seller confirms order
    function confirmOrder(uint order_id) public {
        require(msg.sender == seller);
        
        // Order must be valid and pending
        require(orders[order_id].init);
        require(orders[order_id].status == OrderStatus.PENDING);

        orders[order_id].status = OrderStatus.CONFIRMED;

        emit OrderConfirmed(order_id);
    }

    // (3) Seller initiates invoice, s.c. sends
    function sendInvoice(uint order_id) public {
        require(msg.sender == seller);

        // Order must be valid and confirmed
        require(orders[order_id].init);
        require(orders[order_id].status == OrderStatus.CONFIRMED);

        invoices[invoiceseq] = Invoice(invoiceseq, order_id, orders[order_id].total, block.timestamp, block.timestamp + 1 days,
                                       InvoiceStatus.UNPAID, true);

        emit InvoiceSent(invoiceseq);
        invoiceseq++;
    }

}
