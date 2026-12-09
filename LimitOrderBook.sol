// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

/// @notice Side of the order book.
enum Side {
    Buy,
    Sell
}

/// @title OrderMath
/// @notice Escrow calculations shared by the order book.
library OrderMath {
    /// @notice Returns the ETH a maker must escrow for an order.
    /// @dev Buy orders escrow quote value; sell orders escrow base units.
    function escrowFor(Side side, uint256 price, uint256 amount) internal pure returns (uint256) {
        if (side == Side.Buy) {
            return price * amount;
        }
        return amount;
    }
}

/// @title LimitOrderBook
/// @notice Places and cancels escrowed limit orders without matching.
/// @dev This is a learning contract; it does not execute trades.
contract LimitOrderBook {
    struct Order {
        address maker;
        Side side;
        uint256 price;
        uint256 amount;
        uint256 escrow;
        bool open;
    }

    struct OrderView {
        uint256 id;
        address maker;
        Side side;
        uint256 price;
        uint256 amount;
        uint256 escrow;
        bool open;
    }

    uint256 public constant LIMIT_CEILING = 1e30;

    address public owner;
    bool public paused;
    uint256 public maxPrice;
    uint256 public maxAmount;
    uint256 public maxOpenOrdersPerMaker;
    uint256 public orderCount;
    uint256 public openOrderCount;

    mapping(uint256 => Order) private _orders;
    mapping(address => uint256) public openOrdersOf;

    bool private _entered;

    event OrderPlaced(
        uint256 indexed id,
        address indexed maker,
        Side side,
        uint256 price,
        uint256 amount,
        uint256 escrow
    );
    event OrderCancelled(uint256 indexed id, address indexed maker, uint256 refund);
    event Paused(address indexed account);
    event Unpaused(address indexed account);
    event LimitsUpdated(uint256 maxPrice, uint256 maxAmount, uint256 maxOpenOrdersPerMaker);
    event OwnershipTransferred(address indexed previousOwner, address indexed newOwner);

    error NotOwner();
    error BookPaused();
    error Reentrancy();
    error ZeroAmount();
    error PriceOutOfBounds(uint256 price, uint256 maxPrice);
    error AmountOutOfBounds(uint256 amount, uint256 maxAmount);
    error IncorrectEscrow(uint256 expected, uint256 received);
    error OrderNotFound(uint256 id);
    error OrderNotOpen(uint256 id);
    error NotMaker(uint256 id, address caller);
    error TooManyOpenOrders(address maker);
    error TransferFailed();
    error InvalidAddress();
    error InvalidLimit();

    modifier onlyOwner() {
        if (msg.sender != owner) revert NotOwner();
        _;
    }

    modifier whenNotPaused() {
        if (paused) revert BookPaused();
        _;
    }

    modifier nonReentrant() {
        if (_entered) revert Reentrancy();
        _entered = true;
        _;
        _entered = false;
    }

    constructor() {
        owner = msg.sender;
        maxPrice = 1 ether;
        maxAmount = 1_000_000 ether;
        maxOpenOrdersPerMaker = 32;
        emit OwnershipTransferred(address(0), msg.sender);
    }

    /// @notice Places a limit order and escrows the required ETH.
    /// @param side Buy escrows price times amount; sell escrows amount.
    /// @param price Quote price per base unit in wei.
    /// @param amount Base units for sell orders or quote units for buy orders.
    /// @return id New order identifier.
    function place(Side side, uint256 price, uint256 amount)
        external
        payable
        whenNotPaused
        nonReentrant
        returns (uint256 id)
    {
        if (amount == 0) revert ZeroAmount();
        if (price == 0 || price > maxPrice) revert PriceOutOfBounds(price, maxPrice);
        if (amount > maxAmount) revert AmountOutOfBounds(amount, maxAmount);
        if (openOrdersOf[msg.sender] >= maxOpenOrdersPerMaker) revert TooManyOpenOrders(msg.sender);

        uint256 escrow = OrderMath.escrowFor(side, price, amount);
        if (msg.value != escrow) revert IncorrectEscrow(escrow, msg.value);

        id = ++orderCount;
        _orders[id] = Order({
            maker: msg.sender,
            side: side,
            price: price,
            amount: amount,
            escrow: escrow,
            open: true
        });
        openOrdersOf[msg.sender] += 1;
        openOrderCount += 1;

        emit OrderPlaced(id, msg.sender, side, price, amount, escrow);
    }

    /// @notice Cancels an open order and returns its escrow to the maker.
    /// @param id Order identifier to cancel.
    function cancel(uint256 id) external nonReentrant {
        Order storage order = _orders[id];
        if (order.maker == address(0)) revert OrderNotFound(id);
        if (!order.open) revert OrderNotOpen(id);
        if (order.maker != msg.sender) revert NotMaker(id, msg.sender);

        uint256 refund = order.escrow;
        order.open = false;
        order.escrow = 0;
        openOrdersOf[msg.sender] -= 1;
        openOrderCount -= 1;

        emit OrderCancelled(id, msg.sender, refund);
        (bool sent, ) = payable(msg.sender).call{value: refund}('');
        if (!sent) revert TransferFailed();
    }

    /// @notice Pauses or unpauses new order placement.
    function setPaused(bool value) external onlyOwner {
        paused = value;
        if (value) {
            emit Paused(msg.sender);
        } else {
            emit Unpaused(msg.sender);
        }
    }

    /// @notice Updates order size and maker limits.
    function setLimits(
        uint256 newMaxPrice,
        uint256 newMaxAmount,
        uint256 newMaxOpenOrdersPerMaker
    ) external onlyOwner {
        if (newMaxPrice == 0 || newMaxAmount == 0) revert InvalidLimit();
        if (newMaxPrice > LIMIT_CEILING || newMaxAmount > LIMIT_CEILING) revert InvalidLimit();
        if (newMaxOpenOrdersPerMaker == 0 || newMaxOpenOrdersPerMaker > 256) revert InvalidLimit();
        maxPrice = newMaxPrice;
        maxAmount = newMaxAmount;
        maxOpenOrdersPerMaker = newMaxOpenOrdersPerMaker;
        emit LimitsUpdated(newMaxPrice, newMaxAmount, newMaxOpenOrdersPerMaker);
    }

    /// @notice Transfers owner control to a new address.
    function transferOwnership(address newOwner) external onlyOwner {
        if (newOwner == address(0)) revert InvalidAddress();
        address previousOwner = owner;
        owner = newOwner;
        emit OwnershipTransferred(previousOwner, newOwner);
    }

    /// @notice Returns one order, including closed orders.
    function getOrder(uint256 id) external view returns (OrderView memory) {
        Order storage order = _orders[id];
        if (order.maker == address(0)) revert OrderNotFound(id);
        return _toView(id, order);
    }

    /// @notice Returns several orders in one call.
    function getOrders(uint256[] calldata ids) external view returns (OrderView[] memory result) {
        result = new OrderView[](ids.length);
        for (uint256 i = 0; i < ids.length; i++) {
            Order storage order = _orders[ids[i]];
            if (order.maker == address(0)) revert OrderNotFound(ids[i]);
            result[i] = _toView(ids[i], order);
        }
    }

    /// @notice Returns whether an order is still open.
    function isOpen(uint256 id) external view returns (bool) {
        return _orders[id].open;
    }

    /// @notice Previews the ETH required for an order.
    function previewEscrow(Side side, uint256 price, uint256 amount) public pure returns (uint256) {
        return OrderMath.escrowFor(side, price, amount);
    }

    /// @notice Returns the best open buy order id and price.
    function bestBid() external view returns (uint256 id, uint256 price) {
        return _best(Side.Buy);
    }

    /// @notice Returns the best open sell order id and price.
    function bestAsk() external view returns (uint256 id, uint256 price) {
        return _best(Side.Sell);
    }

    /// @notice Returns aggregate counters and active limits.
    function bookStats()
        external
        view
        returns (
            uint256 totalOrders,
            uint256 openOrders,
            bool isPaused,
            uint256 priceLimit,
            uint256 amountLimit,
            uint256 makerLimit
        )
    {
        return (orderCount, openOrderCount, paused, maxPrice, maxAmount, maxOpenOrdersPerMaker);
    }

    function _best(Side side) internal view returns (uint256 bestId, uint256 bestPrice) {
        for (uint256 i = 1; i <= orderCount; i++) {
            Order storage order = _orders[i];
            if (!order.open || order.side != side) continue;
            if (bestId == 0) {
                bestId = i;
                bestPrice = order.price;
                continue;
            }
            if (side == Side.Buy) {
                if (order.price > bestPrice) {
                    bestId = i;
                    bestPrice = order.price;
                }
            } else {
                if (order.price < bestPrice) {
                    bestId = i;
                    bestPrice = order.price;
                }
            }
        }
    }

    function _toView(uint256 id, Order storage order) internal view returns (OrderView memory) {
        return OrderView({
            id: id,
            maker: order.maker,
            side: order.side,
            price: order.price,
            amount: order.amount,
            escrow: order.escrow,
            open: order.open
        });
    }

    receive() external payable {
        revert TransferFailed();
    }
}
