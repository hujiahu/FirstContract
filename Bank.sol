// SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;

/*
==================== 逐词 / 修饰符速查表 ====================
pragma      编译指令：告诉编译器用哪个版本的 Solidity
solidity    编程语言名称
^0.8.0      版本范围：>=0.8.0 且 <0.9.0

可见性修饰符（谁能调用）
public      公开的：合约内外都能调用；状态变量会自动生成 getter 函数
external    外部的：只能从合约外部调用（本合约内部需用 this.f()）
internal    内部的：仅本合约和子合约可用
private     私有的：仅本合约内部可用，子合约也不可用

状态可变性修饰符（是否改状态 / 是否收钱）
view        只读：可读状态但不能写；调用不发交易、不花 gas（链下调用时）
pure        纯函数：既不读状态也不写状态
payable     可付款：函数/地址可以接收 ETH，msg.value 才会有值

数据位置修饰符（变量放哪里）
storage     存储：永久写在链上（状态变量默认）
memory      内存：临时存在，函数执行完即释放
calldata    调用数据：只读的临时区域，常用于 external 函数的引用参数

其他关键字
immutable   不可变：只能在 constructor 中赋值一次，部署后永不改变
constant    常量：声明时就要赋值，永不改变
indexed    事件参数索引：方便前端按该参数过滤日志
event       事件：链上日志，前端可监听
emit        触发事件：把事件写到日志里
modifier    自定义修饰符：在函数执行前后插入检查代码
_;          占位符：表示被修饰的函数体插入到这里
constructor 构造函数：部署合约时自动执行一次
receive     接收函数：向合约转账且 data 为空时自动触发
msg.sender  当前调用者地址
msg.value   本次调用附带的 ETH 数量（单位 wei）
this        当前合约自身的地址
balance     地址余额（单位 wei）
require     条件检查：不满足就回滚交易并报错
mapping     映射：类似哈希表，key => value
memory      内存数据位置
external    外部可见
uint256     256 位无符号整数
address     Ethereum 地址类型（20 字节）
wei         最小单位，1 ETH = 10^18 wei
=========================================================
*/

/// @title Bank
/// @notice 支持任意地址存入 ETH，记录每个地址的累计存款，并维护存款金额前三名。
/// @dev 只有部署合约的管理员（admin）可以提取合约中的全部 ETH。
contract Bank { // contract=合约关键字；Bank=合约名称；{=合约体开始

    /// @notice 合约管理员，部署时确定为部署者
    address public immutable admin; 
    // address=地址类型；public=公开可见并自动生成 getter；immutable=部署后不可改；admin=变量名

    /// @notice 每个地址的累计存款金额（单位：wei）
    mapping(address => uint256) public deposits;
    // mapping=映射表；address=键类型（存款人地址）；uint256=值类型（金额）；
    // public=生成 getter；deposits=映射变量名

    /// @notice 所有存过款的地址，用于重算前三名
    address[] private _depositors;
    // address[]=address 的动态数组；private=仅本合约内部可访问；_depositors=数组名

    /// @notice 按存款金额从高到低排列的前三名地址；不足三人时剩余位置为 address(0)
    address[3] public topDepositors;
    // address[3]=固定长度为 3 的地址数组；public=自动生成按下标访问的 getter

    event Deposited(address indexed account, uint256 amount, uint256 totalDeposit);
    // event=定义事件；Deposited=事件名；indexed=该参数建立索引便于前端过滤；
    // account=存款人地址（address）；amount=本次金额；totalDeposit=累计金额

    event Withdrawn(address indexed admin, uint256 amount);
    // Withdrawn=提现事件；admin=提现管理员地址；amount=提现金额

    modifier onlyAdmin() { // modifier=自定义修饰符；onlyAdmin=修饰符名；()=无参数
        require(msg.sender == admin, "Bank: caller is not the admin");
        // require=条件检查，false 则回滚；msg.sender=调用者地址；== 判断是否相等；后面是错误提示字符串
        _; // _;=占位符，执行到这里时把被修饰函数的函数体原样插入
    }

    constructor() { // constructor=构造函数，部署时自动执行一次，无参数
        admin = msg.sender; // 把部署者地址赋给 admin，作为唯一管理员
    }

    /// @notice 通过 MetaMask 调用该函数并附带 ETH 完成存款
    function deposit() external payable { 
    // function=函数关键字；deposit=函数名；external=只能外部调用；
    // payable=可接收 ETH；{=函数体开始
        _recordDeposit(); // 调用内部函数：记录存款、更新排行榜、触发事件
    }

    /// @notice 直接向合约地址转账 ETH（data 为空）也会被视为存款
    receive() external payable { 
    // receive=特殊接收函数，空 data 转账自动触发；external=外部；payable=可收 ETH
        _recordDeposit(); // 同样走存款记录逻辑
    }

    /// @notice 查询前三名地址及其对应存款金额
    function getTopDepositors()
        external  // 外部可见
        view      // 只读，不修改链上状态
        returns (address[3] memory accounts, uint256[3] memory amounts)
        // returns=返回声明；address[3] memory=内存中的地址数组；accounts=返回变量1
        // uint256[3] memory=内存中的金额数组；amounts=返回变量2
    {
        accounts = topDepositors; 
        // 把存储中的 topDepositors 拷贝到内存变量 accounts
        for (uint256 i = 0; i < 3; ++i) { 
        // for=循环；uint256 i=循环变量；i=0 初始值；i<3 条件；++i 每次自增 1
            if (accounts[i] != address(0)) { 
            // if=条件判断；!= 不等于；address(0)=零地址（表示空位）
                amounts[i] = deposits[accounts[i]];
                // 按地址查 mapping，得到该地址的累计存款金额
            }
        }
    }

    /// @notice 管理员提取合约中的全部 ETH
    function withdraw() external onlyAdmin { 
    // onlyAdmin=应用自定义修饰符，先检查 msg.sender 是否为 admin，不满足直接回滚
        uint256 amount = address(this).balance;
        // this=当前合约；address(this).balance=合约自身 ETH 余额（wei）；amount=局部变量
        require(amount > 0, "Bank: no ETH to withdraw");
        // 余额必须大于 0，否则回滚并提示

        (bool success, ) = payable(admin).call{value: amount}("");
        // payable(admin)=把地址转成可收款地址；call=底层调用；{value:amount}=附带 amount 的 ETH；
        // ""=不传调用数据；返回两个值：bool success 表示是否成功，第二个返回值用空位忽略

        require(success, "Bank: ETH transfer failed");
        // 转账失败则回滚

        emit Withdrawn(admin, amount);
        // emit=触发 Withdrawn 事件，记录本次提现
    }

    function _recordDeposit() internal { 
    // internal=仅本合约内部调用；下划线开头是常见命名习惯，表示内部函数
        require(msg.value > 0, "Bank: deposit amount must be greater than 0");
        // msg.value=本次调用附带的 ETH（wei）；必须大于 0

        if (deposits[msg.sender] == 0) {
        // 如果该地址第一次存款（累计金额为 0）
            _depositors.push(msg.sender);
            // push=向动态数组末尾追加一个元素（存款人地址）
        }
        deposits[msg.sender] += msg.value;
        // += 累加：累计存款 = 原金额 + 本次金额

        _refreshTopDepositors(); // 重新计算前三名

        emit Deposited(msg.sender, msg.value, deposits[msg.sender]);
        // 触发存款事件：记录调用者、本次金额、累计金额
    }

    /// @dev 从全部存款人中选出金额最高的三个地址，金额相同时先存款者优先。
    ///      每次存款后重算，保证前三名始终准确。
    function _refreshTopDepositors() internal {
        uint256 n = _depositors.length > 3 ? 3 : _depositors.length;
        // length=数组长度；? :=三元运算符；n=取 min(存款人数, 3)

        for (uint256 i = 0; i < n; ++i) {
            topDepositors[i] = _depositors[i];
            // 先把前 n 个存款人直接放入排行榜
        }

        for (uint256 i = 0; i < n; ++i) {
        // 选择排序：每一轮找当前位置之后金额最大的人
            uint256 maxIndex = i;
            // maxIndex=当前发现的最大金额所在下标

            for (uint256 j = i + 1; j < n; ++j) {
                if (deposits[_depositors[j]] > deposits[_depositors[maxIndex]]) {
                // > 大于；比较两人的累计存款
                    maxIndex = j;
                    // 发现更大的，更新最大下标
                }
            }
            if (maxIndex != i) {
                address previous = topDepositors[i];
                // previous=临时变量，保存原位置的地址
                topDepositors[i] = topDepositors[maxIndex];
                topDepositors[maxIndex] = previous;
                // 三步完成两个元素的交换
            }
        }

        for (uint256 i = n; i < 3; ++i) {
            topDepositors[i] = address(0);
            // 多余位置填零地址，表示空位
        }
    }
}
