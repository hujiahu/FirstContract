// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;


/// @title IBank 接口
/// @notice Admin 只依赖接口调用 BigBank，降低耦合
interface IBank {
    /// @notice 存款（ payable 才能接收 ETH）
    function deposit() external payable;

    /// @notice 取款，只有 Owner 可调用
    function withdraw(uint256 amount) external;

    /// @notice 查询某地址在账本中的可用余额
    function balanceOf(address account) external view returns (uint256);

    /// @notice 查询合约实际持有的 ETH 数量
    function getBalance() external view returns (uint256);

    /// @notice 查询当前 Owner 地址
    function owner() external view returns (address);

    /// @notice 转移 Owner 地址
    function transferOwnership(address newOwner) external;
}

/// @title Bank 基础银行合约
/// @notice 提供存款、取款、Owner 管理；取款权限用 modifier 控制
contract Bank is IBank {
    /// @notice 合约所有者，只有该地址可取款和转移所有权
    address public override owner;

    /// @notice 账本：记录各地址累计存入的 ETH，取款时同步扣减，保证资金进出对称
    mapping(address => uint256) public override balanceOf;

    /// @notice 存款事件
    event Deposited(address indexed account, uint256 amount);

    /// @notice 取款事件
    event Withdrawn(address indexed to, uint256 amount);

    /// @notice Owner 变更事件
    event OwnershipTransferred(address indexed previousOwner, address indexed newOwner);

    /// @notice 权限修饰符：限制调用者必须为 Owner
    modifier onlyOwner() {
        require(msg.sender == owner, "Bank: caller is not the owner");
        _;
    }

    /// @notice 重入锁状态，防止提款过程中被再次调用
    bool private locked;

    /// @notice 重入保护修饰符
    modifier nonReentrant() {
        require(!locked, "Bank: reentrant call");
        locked = true;
        _;
        locked = false;
    }

    /// @notice 存款条件修饰符：最低存款额校验
    /// @param minAmount 允许的最小存款金额
    modifier validDeposit(uint256 minAmount) {
        require(msg.value >= minAmount, "Bank: deposit below minimum");
        _;
    }

    /// @notice 构造函数：部署者为初始 Owner
    constructor() {
        owner = msg.sender;
        emit OwnershipTransferred(address(0), msg.sender);
    }

    /// @notice 存款函数：记录到账本，可被子类重写
    function deposit() public payable virtual override validDeposit(0) {
        require(msg.value > 0, "Bank: zero deposit");
        balanceOf[msg.sender] += msg.value;
        emit Deposited(msg.sender, msg.value);
    }

    /// @notice 取款函数：仅 Owner 可调用，金额不得超过账本余额与合约余额
    /// @param amount 取款金额
    function withdraw(uint256 amount)
        external
        override
        onlyOwner
        nonReentrant
    {
        require(amount > 0, "Bank: zero amount");
        require(balanceOf[owner] >= amount, "Bank: ledger balance insufficient");
        require(address(this).balance >= amount, "Bank: contract balance insufficient");

        // 先扣账本再转账，保证资金进出对称
        balanceOf[owner] -= amount;

        // call 转发全部 gas，兼容 Owner 是合约的情况
        (bool ok, ) = payable(owner).call{value: amount}("");
        require(ok, "Bank: transfer failed");

        emit Withdrawn(owner, amount);
    }

    /// @notice 查询合约实际 ETH 余额
    function getBalance() external view virtual override returns (uint256) {
        return address(this).balance;
    }

    /// @notice Owner 转移函数：部署后由部署者调用，把 Owner 交给 Admin 合约
    /// @param newOwner 新的 Owner 地址
    function transferOwnership(address newOwner) public virtual override onlyOwner {
        require(newOwner != address(0), "Bank: zero address");
        address previous = owner;
        owner = newOwner;
        emit OwnershipTransferred(previous, newOwner);
    }

    /// @notice 接收纯 ETH 转账时触发，否则转账会失败
    receive() external payable {}

    /// @notice 接收带 calldata 的转账时触发，保证任何 ETH 都能进入合约
    fallback() external payable {}
}

/// @title BigBank 合约
/// @notice 继承 Bank，用 modifier 收紧存款条件，入口限定为 Owner(Admin)
contract BigBank is Bank {
    /// @notice 单笔最低存款额：0.01 ETH
    uint256 public constant MIN_DEPOSIT = 0.01 ether;

    /// @notice 存款条件一：只允许 Owner(Admin) 存入，杜绝游离在账本外的资金
    modifier onlyOwnerDeposit() {
        require(msg.sender == owner, "BigBank: deposit only via owner");
        _;
    }

    /// @notice 存款条件二：单笔金额不得低于 MIN_DEPOSIT
    modifier enoughDeposit() {
        require(msg.value >= MIN_DEPOSIT, "BigBank: deposit below minimum");
        _;
    }

    /// @notice 构造函数：沿用父类初始化逻辑
    constructor() Bank() {}

    /// @notice 重写父类存款：不走 super，由本合约的 modifier 完全接管条件
    function deposit() public payable virtual override enoughDeposit onlyOwnerDeposit  {
        balanceOf[msg.sender] += msg.value;
        emit Deposited(msg.sender, msg.value);
    }
}

