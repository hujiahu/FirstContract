// SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;

/// @notice ERC1363 接收者回调接口
interface IERC1363Receiver {
    function onTransferReceived(
        address operator,
        address from,
        uint256 value,
        bytes calldata data
    ) external returns (bytes4);
}

/// @notice ERC1363 授权回调接口
interface IERC1363Spender {
    function onApprovalReceived(
        address owner,
        uint256 value,
        bytes calldata data
    ) external returns (bytes4);
}

/// @notice 精简 ERC20 基类（自包含，无需 OpenZeppelin 等外部依赖）
abstract contract ERC20 {
    string public name;
    string public symbol;
    uint256 public totalSupply;
    mapping(address => uint256) public balanceOf;
    mapping(address => mapping(address => uint256)) public allowance;

    event Transfer(address indexed from, address indexed to, uint256 value);
    event Approval(address indexed owner, address indexed spender, uint256 value);

    constructor(string memory _name, string memory _symbol) {
        name = _name;
        symbol = _symbol;
    }

    function transfer(address to, uint256 value) public virtual returns (bool) {
        _transfer(msg.sender, to, value);
        return true;
    }

    function approve(address spender, uint256 value) public virtual returns (bool) {
        _approve(msg.sender, spender, value);
        return true;
    }

    function transferFrom(address from, address to, uint256 value) public virtual returns (bool) {
        _spendAllowance(from, msg.sender, value);
        _transfer(from, to, value);
        return true;
    }

    function _transfer(address from, address to, uint256 value) internal {
        require(to != address(0), "ERC20: transfer to zero address");
        require(balanceOf[from] >= value, "ERC20: insufficient balance");
        unchecked {
            balanceOf[from] -= value;
            balanceOf[to] += value;
        }
        emit Transfer(from, to, value);
    }

    function _mint(address to, uint256 value) internal {
        require(to != address(0), "ERC20: mint to zero address");
        totalSupply += value;
        unchecked {
            balanceOf[to] += value;
        }
        emit Transfer(address(0), to, value);
    }

    function _approve(address owner, address spender, uint256 value) internal {
        require(owner != address(0), "ERC20: approve from zero address");
        require(spender != address(0), "ERC20: approve to zero address");
        allowance[owner][spender] = value;
        emit Approval(owner, spender, value);
    }

    function _spendAllowance(address owner, address spender, uint256 value) internal {
        uint256 current = allowance[owner][spender];
        if (current != type(uint256).max) {
            require(current >= value, "ERC20: insufficient allowance");
            unchecked {
                allowance[owner][spender] = current - value;
            }
        }
    }
}

/// @notice 支持 ERC1363 回调的 ERC20 Token（自包含，可直接编译部署）
contract MyToken is ERC20 {
    // onTransferReceived / onApprovalReceived 必须返回的 magic value
    bytes4 private constant _ERC1363_RECEIVED = 0x88a7ca5c;
    bytes4 private constant _ERC1363_APPROVAL_RECEIVED = 0x7b04a2d0;

    constructor() ERC20("MyToken", "MTK") {
        _mint(msg.sender, 1_000_000 * 10 ** 18);
    }

    /*//////////////////////////////////////////////////////////////
                            transferAndCall
    //////////////////////////////////////////////////////////////*/

    function transferAndCall(address to, uint256 value) public returns (bool) {
        return transferAndCall(to, value, "");
    }

    function transferAndCall(address to, uint256 value, bytes memory data) public returns (bool) {
        _transfer(msg.sender, to, value);
        _checkOnTransferReceived(msg.sender, msg.sender, to, value, data);
        return true;
    }

    /*//////////////////////////////////////////////////////////////
                           transferFromAndCall
    //////////////////////////////////////////////////////////////*/

    function transferFromAndCall(address from, address to, uint256 value) public returns (bool) {
        return transferFromAndCall(from, to, value, "");
    }

    function transferFromAndCall(address from, address to, uint256 value, bytes memory data) public returns (bool) {
        _spendAllowance(from, msg.sender, value);
        _transfer(from, to, value);
        _checkOnTransferReceived(msg.sender, from, to, value, data);
        return true;
    }

    /*//////////////////////////////////////////////////////////////
                             approveAndCall
    //////////////////////////////////////////////////////////////*/

    function approveAndCall(address spender, uint256 value) public returns (bool) {
        return approveAndCall(spender, value, "");
    }

    function approveAndCall(address spender, uint256 value, bytes memory data) public returns (bool) {
        _approve(msg.sender, spender, value);
        _checkOnApprovalReceived(msg.sender, spender, value, data);
        return true;
    }

    /*//////////////////////////////////////////////////////////////
                           内部回调校验
    //////////////////////////////////////////////////////////////*/

    function _checkOnTransferReceived(
        address operator,
        address from,
        address to,
        uint256 value,
        bytes memory data
    ) internal {
        if (to.code.length == 0) return; // EOA 无需回调

        try IERC1363Receiver(to).onTransferReceived(operator, from, value, data) returns (bytes4 retval) {
            require(retval == _ERC1363_RECEIVED, "MyToken: bad onTransferReceived return");
        } catch (bytes memory reason) {
            if (reason.length == 0) {
                revert("MyToken: transfer to non IERC1363Receiver implementer");
            } else {
                assembly {
                    revert(add(32, reason), mload(reason))
                }
            }
        }
    }

    function _checkOnApprovalReceived(
        address owner,
        address spender,
        uint256 value,
        bytes memory data
    ) internal {
        if (spender.code.length == 0) return;

        try IERC1363Spender(spender).onApprovalReceived(owner, value, data) returns (bytes4 retval) {
            require(retval == _ERC1363_APPROVAL_RECEIVED, "MyToken: bad onApprovalReceived return");
        } catch (bytes memory reason) {
            if (reason.length == 0) {
                revert("MyToken: approve to non IERC1363Spender implementer");
            } else {
                assembly {
                    revert(add(32, reason), mload(reason))
                }
            }
        }
    }
}
