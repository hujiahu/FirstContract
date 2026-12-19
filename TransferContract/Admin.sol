// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;
import "./bank.sol";
/// @title Admin 董事会合约
/// @notice 作为 BigBank 的 Owner，通过投票共同决定资金支出
/// @dev 调用链：EOA -> Admin -> BigBank；BigBank -> Admin -> 收款人
contract Admin {
    /// @notice 目标 BigBank 接口实例，不可变f
    IBank public immutable bigBank;

    /// @notice 提款提案结构
    struct Proposal {
        address payable to; // 收款人
        uint256 amount; // 提款金额
        uint256 votes; // 已获得票数
        bool executed; // 是否已执行
    }

    /// @notice 董事地址列表
    address[] public directors;

    /// @notice 董事资格映射：地址 -> 是否为董事
    mapping(address => bool) public isDirector;

    /// @notice 投票记录：提案 id -> 董事地址 -> 是否已投票
    mapping(uint256 => mapping(address => bool)) public voted;

    /// @notice 全部提款提案
    Proposal[] public proposals;

    /// @notice 通过阈值：严格过半票数
    uint256 public requiredVotes;

    /// @notice EOA 通过 Admin 存款的事件
    event Deposited(address indexed from, uint256 amount);

    /// @notice 提案创建事件
    event ProposalCreated(uint256 indexed id, address indexed to, uint256 amount);

    /// @notice 投票事件
    event Voted(uint256 indexed id, address indexed director, uint256 votes);

    /// @notice 提案执行完成事件
    event Executed(uint256 indexed id, address indexed to, uint256 amount);

    /// @notice 权限修饰符：仅董事可调用
    modifier onlyDirector() {
        require(isDirector[msg.sender], "Admin: caller is not a director");
        _;
    }

    /// @notice 构造函数
    /// @param _bigBank BigBank 合约地址
    /// @param _directors 董事地址数组，至少两位
    constructor(IBank _bigBank, address[] memory _directors) {
        require(address(_bigBank) != address(0), "Admin: zero bank address");
        bigBank = _bigBank;
        for (uint256 i = 0; i < _directors.length; i++) {
            address d = _directors[i];
            require(d != address(0), "Admin: zero director");
            if (!isDirector[d]) {
                isDirector[d] = true;
                directors.push(d);
            }
        }
        require(directors.length >= 2, "Admin: need at least two directors");
        requiredVotes = directors.length / 2 + 1;
    }

    /// @notice BigBank 放款时把 ETH 转到 Owner(本合约)，必须能收 ETH
    receive() external payable {}

    /// @notice 兼容带数据的 ETH 转入
    fallback() external payable {}

    /// @notice EOA 存款入口：先进入 Admin，再由 Admin 转存进 BigBank
    function deposit() external payable {
        require(msg.value > 0, "Admin: zero deposit");
        bigBank.deposit{value: msg.value}();
        emit Deposited(msg.sender, msg.value);
    }

    /// @notice 董事发起提款提案
    /// @param to 收款人地址
    /// @param amount 提款金额
    /// @return id 新提案的编号
    function createProposal(address payable to, uint256 amount) external onlyDirector returns (uint256 id) {
        require(to != address(0), "Admin: zero recipient");
        require(amount > 0, "Admin: zero amount");
        require(amount <= bigBank.balanceOf(address(this)), "Admin: amount exceeds credit");
        id = proposals.length;
        proposals.push(Proposal({to: to, amount: amount, votes: 0, executed: false}));
        emit ProposalCreated(id, to, amount);
    }

    /// @notice 董事投票；达到 requiredVotes 后自动执行提款
    /// @param id 提案编号
    function vote(uint256 id) external onlyDirector {
        require(id < proposals.length, "Admin: bad proposal id");
        Proposal storage p = proposals[id];
        require(!p.executed, "Admin: already executed");
        require(!voted[id][msg.sender], "Admin: already voted");
        voted[id][msg.sender] = true;
        p.votes += 1;
        emit Voted(id, msg.sender, p.votes);
        if (p.votes >= requiredVotes) {
            _execute(id);
        }
    }

    /// @notice 内部执行：先由 BigBank 放款给 Admin，再由 Admin 付给收款人
    /// @param id 提案编号
    function _execute(uint256 id) internal {
        Proposal storage p = proposals[id];
        p.executed = true;
        bigBank.withdraw(p.amount);
        (bool ok, ) = p.to.call{value: p.amount}("");
        require(ok, "Admin: payout failed");
        emit Executed(id, p.to, p.amount);
    }

    /// @notice 查询 Admin 在 BigBank 账本上的可用余额
    function credit() external view returns (uint256) {
        return bigBank.balanceOf(address(this));
    }

    /// @notice 查询 BigBank 合约实际持有的 ETH
    function vaultBalance() external view returns (uint256) {
        return address(bigBank).balance;
    }
}