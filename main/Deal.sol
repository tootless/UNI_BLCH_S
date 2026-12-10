// SPDX-License-Identifier: GPL-3.0
pragma solidity ^0.8.20;

contract Deal {
/// Addresses

    // Seller, Buyer addresses (profiles)
    address public seller;
    address public buyer;

    // Address of self-assigned courier 
    address public courier;

/// Events 

    // For every listProduct()
    event ProductListed(uint id, string name, uint stock, price);
    // For every sendOrder() 
    // order_id is unique, changes OrderStatus to PENDING
    event OrderSent(uint order_id, string product_name, uint quantity, address buyer);
    // Changes OrderStatus to CONFIRMED
    event OrderConfirmed(uint order_id, address buyer);
    event InvoiceCreated(uint invoice_id, address buyer);
    // Changes InvoiceStatus to PAID
    event InvoicePaid();
    event Delivered();

/// Data

    // Based on BuyerType, the process specifications for b2c and b2b are determined
    enum BuyerType {
        B2C,
        B2B
    }

    struct Seller {
        address addr;
        string name;

        bool init;
    }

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
        // maybe
        //BuyerType certification;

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

    enum ShipmentStatus {
        SHIPPED,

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

    // Buyer's order. Can contain only one type of item for v0.1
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

        InvoiceStatus status;
        bool init;
    }

    // Map things in order to store them
    mapping(uint => Order) orders;
    mapping(uint => Invoice) invoices;
    mapping(uint => Product) products;
    
    // Sequences aka ids
    uint orderseq;
    uint invoiceseq;
    uint productseq;

/// Functions, markings "(1)", "(2)", ... represent the sequence of order fulfillment flow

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
        productseq++;

        emit ProductListed(productseq, product_name, product_stock, product_price);
    }
    
    // (2) Buyer places an order
    function sendOrder(uint quantity, string memory product_name) public {
        require(msg.sender == buyer);

        orderseq++;

        // Store order - no shipment yet
        orders[orderseq] = Order(orderseq, product_name, quantity, 0, 
                                 Shipment(0, 0, 0, 0, 0, 0, "", false), OrderStatus.PENDING, true);
        
        emit OrderSent(orderseq, product_name, quantity, buyer);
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

    // (3) Seller initiates invoice sending
    function sendInvoice() payable public {
        
    }

}
