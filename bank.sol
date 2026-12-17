// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

/// @title Bank - 基础银行合约
/// @notice 提供存款、取款与管理员（owner）管理
contract Bank {
    address public owner;

    event Deposited(address indexed account, uint256 amount);
    event Withdrawn(address indexed account, uint256 amount);
    event OwnershipTransferred(address indexed previousOwner, address indexed newOwner);

    constructor() {
        owner = msg.sender;
    }

    /// @notice 仅管理员可调用
    modifier onlyOwner() {
        require(msg.sender == owner, "Bank: caller is not the owner");
        _;
    }

    /// @notice 存款
    function deposit() public payable virtual {
        require(msg.value > 0, "Bank: deposit must be greater than zero");
        emit Deposited(msg.sender, msg.value);
    }

    /// @notice 管理员取走全部余额
    function withdraw() public virtual onlyOwner {
        uint256 balance = address(this).balance;
        require(balance > 0, "Bank: balance is zero");

        (bool success, ) = payable(owner).call{value: balance}("");
        require(success, "Bank: transfer failed");

        emit Withdrawn(owner, balance);
    }

    /// @notice 转移管理员权限
    function transferOwnership(address newOwner) public virtual onlyOwner {
        require(newOwner != address(0), "Bank: new owner is the zero address");
        emit OwnershipTransferred(owner, newOwner);
        owner = newOwner;
    }

    /// @notice 直接转账视为存款（同样受子类 modifier 约束）
    receive() external payable {
        deposit();
    }
}

/// @title BigBank - 限制最低存款额的银行
/// @notice 只有 msg.value > 0.001 ether 才能存款
contract BigBank is Bank {
    uint256 public constant MIN_DEPOSIT = 0.001 ether;

    /// @notice 权限控制：存款额必须严格大于 0.001 ether
    modifier onlyLargeDeposit() {
        require(msg.value > MIN_DEPOSIT, "BigBank: deposit must be greater than 0.001 ether");
        _;
    }

    /// @notice 重写存款，套用最低额度 modifier
    function deposit() public payable override onlyLargeDeposit {
        super.deposit();
    }
}

/// @title Admin - BigBank 的管理员合约
/// @notice 由它调用 BigBank.withdraw()，收到的 ether 转发给受益人
contract Admin {
    BigBank public immutable bank;
    address public immutable beneficiary;

    constructor(BigBank _bank, address _beneficiary) {
        require(address(_bank) != address(0), "Admin: bank is the zero address");
        require(_beneficiary != address(0), "Admin: beneficiary is the zero address");
        bank = _bank;
        beneficiary = _beneficiary;
    }

    /// @notice 只有本合约是 BigBank 的 owner 时才能成功取款
    function withdraw() external {
        bank.withdraw();
    }

    receive() external payable {
        uint256 balance = address(this).balance;
        if (balance > 0) {
            (bool success, ) = payable(beneficiary).call{value: balance}("");
            require(success, "Admin: forward to beneficiary failed");
        }
    }
}
