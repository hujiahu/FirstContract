// SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;

import {IERC1363Receiver} from "./myToken.sol";

/// @notice 在 ERC1363 回调中把转入的 Token 记入存款账本
contract TokenBank is IERC1363Receiver {
    // 用户 => 存入数量（本合约只对接一个 Token，如需多 Token 可改为 mapping(token => mapping(user => uint)))
    mapping(address => uint256) public balanceOf;

    event Deposit(address indexed from, uint256 amount);
    event Withdraw(address indexed to, uint256 amount);

    /// @notice MyToken.transferAndCall(bank, amount) 转账完成后自动回调这里，完成"存入"
    /// @param operator 发起 transferAndCall 的人
    /// @param from     Token 的实际转出方（存款人）
    /// @param value    转入数量
    function onTransferReceived(
        address operator,
        address from,
        uint256 value,
        bytes calldata
    ) external override returns (bytes4) {
        // 只允许受信任的 Token 合约触发入账，避免任意地址伪造存款
        require(msg.sender == address(TRUSTED_TOKEN), "TokenBank: only trusted token");

        balanceOf[from] += value;
        emit Deposit(from, value);

        // 必须返回自己的 selector，表示接受该回调
        return this.onTransferReceived.selector;
    }

    // 受信任的 Token 地址（构造时指定，也可写成 immutable 由构造参数注入）
    IERC1363Like public immutable TRUSTED_TOKEN;

    constructor(address token) {
        TRUSTED_TOKEN = IERC1363Like(token);
    }

    function withdraw(uint256 amount) external {
        require(balanceOf[msg.sender] >= amount, "TokenBank: insufficient balance");
        balanceOf[msg.sender] -= amount;
        TRUSTED_TOKEN.transfer(msg.sender, amount);
        emit Withdraw(msg.sender, amount);
    }

    function balance() external view returns (uint256) {
        return balanceOf[msg.sender];
    }
}

/// @notice 取款所需的最小 Token 接口
interface IERC1363Like {
    function transfer(address to, uint256 value) external returns (bool);
}
