// SPDX-License-Identifier: MIT
pragma solidity ^0.8.3;

import {Test, console} from "forge-std/Test.sol";
import {SaveAsset} from "../src/SaveAsset.sol";

// ─────────────────────────────────────────────
// Mock ERC20
// ─────────────────────────────────────────────
contract MockERC20 {
    string public name = "Mock Token";
    string public symbol = "MCK";
    uint8 public decimals = 18;
    uint256 public totalSupply;

    mapping(address => uint256) public balanceOf;
    mapping(address => mapping(address => uint256)) public allowance;

    function mint(address to, uint256 amount) external {
        balanceOf[to] += amount;
        totalSupply += amount;
    }

    function approve(address spender, uint256 amount) external returns (bool) {
        allowance[msg.sender][spender] = amount;
        return true;
    }

    function transfer(address to, uint256 amount) external returns (bool) {
        require(balanceOf[msg.sender] >= amount, "insufficient");
        balanceOf[msg.sender] -= amount;
        balanceOf[to] += amount;
        return true;
    }

    function transferFrom(address from, address to, uint256 amount) external returns (bool) {
        require(balanceOf[from] >= amount, "insufficient balance");
        require(allowance[from][msg.sender] >= amount, "not approved");
        allowance[from][msg.sender] -= amount;
        balanceOf[from] -= amount;
        balanceOf[to] += amount;
        return true;
    }
}

// ═════════════════════════════════════════════
// SaveAsset Tests
// ═════════════════════════════════════════════
contract SaveAssetTest is Test {
    SaveAsset public saveAsset;
    MockERC20 public token;

    address public alice = makeAddr("alice");
    address public bob = makeAddr("bob");

    uint256 constant MINT_AMOUNT = 1000 ether;

    function setUp() public {
        token = new MockERC20();
        saveAsset = new SaveAsset(address(token));

        vm.deal(alice, 10 ether);
        vm.deal(bob, 10 ether);

        token.mint(alice, MINT_AMOUNT);
        token.mint(bob, MINT_AMOUNT);
    }

    // ─────────────────────────────────────────────
    // deposit (ETH)
    // ─────────────────────────────────────────────

    function test_Deposit_Success() public {
        vm.prank(alice);
        saveAsset.deposit{value: 1 ether}();

        assertEq(saveAsset.balances(alice), 1 ether);
    }

    function test_Deposit_AccumulatesBalance() public {
        vm.startPrank(alice);
        saveAsset.deposit{value: 1 ether}();
        saveAsset.deposit{value: 0.5 ether}();
        vm.stopPrank();

        assertEq(saveAsset.balances(alice), 1.5 ether);
    }

    function test_Deposit_UpdatesContractBalance() public {
        vm.prank(alice);
        saveAsset.deposit{value: 2 ether}();

        assertEq(saveAsset.getContractBalance(), 2 ether);
    }

    function test_Deposit_EmitsEvent() public {
        vm.prank(alice);
        vm.expectEmit(true, true, false, false);
        emit SaveAsset.DepositSuccessful(alice, 1 ether);
        saveAsset.deposit{value: 1 ether}();
    }

    function test_Deposit_RevertIf_ZeroValue() public {
        vm.prank(alice);
        vm.expectRevert("Can't deposit zero value");
        saveAsset.deposit{value: 0}();
    }

    // ─────────────────────────────────────────────
    // withdraw (ETH)
    // ─────────────────────────────────────────────

    function test_Withdraw_Success() public {
        vm.startPrank(alice);
        saveAsset.deposit{value: 2 ether}();

        uint256 balanceBefore = alice.balance;
        saveAsset.withdraw(1 ether);
        vm.stopPrank();

        assertEq(saveAsset.balances(alice), 1 ether);
        assertEq(alice.balance - balanceBefore, 1 ether);
    }

    function test_Withdraw_FullAmount() public {
        vm.startPrank(alice);
        saveAsset.deposit{value: 2 ether}();
        saveAsset.withdraw(2 ether);
        vm.stopPrank();

        assertEq(saveAsset.balances(alice), 0);
    }

    function test_Withdraw_EmitsEvent() public {
        vm.startPrank(alice);
        saveAsset.deposit{value: 1 ether}();

        vm.expectEmit(true, true, false, false);
        emit SaveAsset.WithdrawalSuccessful(alice, 1 ether, "");
        saveAsset.withdraw(1 ether);
        vm.stopPrank();
    }

    function test_Withdraw_RevertIf_NoBalance() public {
        vm.prank(alice);
        vm.expectRevert("Insufficient funds");
        saveAsset.withdraw(1 ether);
    }

    function test_Withdraw_RevertIf_OverBalance() public {
        vm.startPrank(alice);
        saveAsset.deposit{value: 1 ether}();

        // underflow will revert since balance would go negative
        vm.expectRevert();
        saveAsset.withdraw(2 ether);
        vm.stopPrank();
    }

    // ─────────────────────────────────────────────
    // getUserSavings
    // ─────────────────────────────────────────────

    function test_GetUserSavings_ReturnsCorrectBalance() public {
        vm.startPrank(alice);
        saveAsset.deposit{value: 3 ether}();
        assertEq(saveAsset.getUserSavings(), 3 ether);
        vm.stopPrank();
    }

    function test_GetUserSavings_ReturnsZeroForNewUser() public {
        vm.prank(alice);
        assertEq(saveAsset.getUserSavings(), 0);
    }

    // ─────────────────────────────────────────────
    // getContractBalance
    // ─────────────────────────────────────────────

    function test_GetContractBalance_ReturnsZeroInitially() public view {
        assertEq(saveAsset.getContractBalance(), 0);
    }

    function test_GetContractBalance_UpdatesAfterDeposit() public {
        vm.prank(alice);
        saveAsset.deposit{value: 1 ether}();

        vm.prank(bob);
        saveAsset.deposit{value: 2 ether}();

        assertEq(saveAsset.getContractBalance(), 3 ether);
    }

    // ─────────────────────────────────────────────
    // depositERC20
    // ─────────────────────────────────────────────

    function test_DepositERC20_Success() public {
        vm.startPrank(alice);
        token.approve(address(saveAsset), 100 ether);
        saveAsset.depositERC20(100 ether);
        vm.stopPrank();

        assertEq(saveAsset.getErc20SavingsBalance(), 0); // called by test contract not alice
        vm.prank(alice);
        assertEq(saveAsset.getErc20SavingsBalance(), 100 ether);
    }

    function test_DepositERC20_TransfersTokensToContract() public {
        vm.startPrank(alice);
        token.approve(address(saveAsset), 100 ether);
        saveAsset.depositERC20(100 ether);
        vm.stopPrank();

        assertEq(token.balanceOf(address(saveAsset)), 100 ether);
        assertEq(token.balanceOf(alice), MINT_AMOUNT - 100 ether);
    }

    function test_DepositERC20_AccumulatesBalance() public {
        vm.startPrank(alice);
        token.approve(address(saveAsset), 200 ether);
        saveAsset.depositERC20(100 ether);
        saveAsset.depositERC20(50 ether);
        assertEq(saveAsset.getErc20SavingsBalance(), 150 ether);
        vm.stopPrank();
    }

    function test_DepositERC20_EmitsEvent() public {
        vm.startPrank(alice);
        token.approve(address(saveAsset), 100 ether);

        vm.expectEmit(true, true, false, false);
        emit SaveAsset.DepositSuccessful(alice, 100 ether);
        saveAsset.depositERC20(100 ether);
        vm.stopPrank();
    }

    function test_DepositERC20_RevertIf_ZeroAmount() public {
        vm.prank(alice);
        vm.expectRevert("Can't send zero value");
        saveAsset.depositERC20(0);
    }

    function test_DepositERC20_RevertIf_InsufficientBalance() public {
        vm.startPrank(alice);
        token.approve(address(saveAsset), MINT_AMOUNT + 1 ether);
        vm.expectRevert("Insufficient funds");
        saveAsset.depositERC20(MINT_AMOUNT + 1 ether);
        vm.stopPrank();
    }

    function test_DepositERC20_RevertIf_NotApproved() public {
        vm.prank(alice);
        vm.expectRevert();
        saveAsset.depositERC20(100 ether);
    }

    // ─────────────────────────────────────────────
    // withdrawERC20
    // ─────────────────────────────────────────────

    function test_WithdrawERC20_Success() public {
        vm.startPrank(alice);
        token.approve(address(saveAsset), 100 ether);
        saveAsset.depositERC20(100 ether);
        saveAsset.withdrawERC20(60 ether);
        assertEq(saveAsset.getErc20SavingsBalance(), 40 ether);
        vm.stopPrank();

        assertEq(token.balanceOf(alice), MINT_AMOUNT - 40 ether);
    }

    function test_WithdrawERC20_FullAmount() public {
        vm.startPrank(alice);
        token.approve(address(saveAsset), 100 ether);
        saveAsset.depositERC20(100 ether);
        saveAsset.withdrawERC20(100 ether);
        assertEq(saveAsset.getErc20SavingsBalance(), 0);
        vm.stopPrank();

        assertEq(token.balanceOf(alice), MINT_AMOUNT);
    }

    function test_WithdrawERC20_EmitsEvent() public {
        vm.startPrank(alice);
        token.approve(address(saveAsset), 100 ether);
        saveAsset.depositERC20(100 ether);

        vm.expectEmit(true, true, false, false);
        emit SaveAsset.WithdrawalSuccessful(alice, 100 ether, "");
        saveAsset.withdrawERC20(100 ether);
        vm.stopPrank();
    }

    function test_WithdrawERC20_RevertIf_ZeroAmount() public {
        vm.prank(alice);
        vm.expectRevert("Can't send zero value");
        saveAsset.withdrawERC20(0);
    }

    function test_WithdrawERC20_RevertIf_InsufficientSavings() public {
        vm.startPrank(alice);
        token.approve(address(saveAsset), 100 ether);
        saveAsset.depositERC20(100 ether);

        vm.expectRevert("Not enough savings");
        saveAsset.withdrawERC20(200 ether);
        vm.stopPrank();
    }

    function test_WithdrawERC20_RevertIf_NoBalance() public {
        vm.prank(alice);
        vm.expectRevert("Not enough savings");
        saveAsset.withdrawERC20(1 ether);
    }

    // ─────────────────────────────────────────────
    // receive / fallback
    // ─────────────────────────────────────────────

    function test_Receive_AcceptsETH() public {
        vm.prank(alice);
        (bool ok,) = address(saveAsset).call{value: 1 ether}("");
        assertTrue(ok);
        assertEq(saveAsset.getContractBalance(), 1 ether);
    }

    function test_Fallback_AcceptsCall() public {
        vm.prank(alice);
        (bool ok,) = address(saveAsset).call(abi.encodeWithSignature("nonExistentFunction()"));
        assertTrue(ok);
    }

    // ─────────────────────────────────────────────
    // Fuzz Tests
    // ─────────────────────────────────────────────

    function testFuzz_DepositAndWithdrawETH(uint96 depositAmount, uint96 withdrawAmount) public {
        vm.assume(depositAmount > 0);
        vm.assume(withdrawAmount > 0 && withdrawAmount <= depositAmount);

        vm.deal(alice, depositAmount);
        vm.startPrank(alice);
        saveAsset.deposit{value: depositAmount}();
        saveAsset.withdraw(withdrawAmount);
        vm.stopPrank();

        assertEq(saveAsset.balances(alice), depositAmount - withdrawAmount);
    }

    function testFuzz_DepositAndWithdrawERC20(uint96 depositAmount, uint96 withdrawAmount) public {
        vm.assume(depositAmount > 0 && depositAmount <= MINT_AMOUNT);
        vm.assume(withdrawAmount > 0 && withdrawAmount <= depositAmount);

        vm.startPrank(alice);
        token.approve(address(saveAsset), depositAmount);
        saveAsset.depositERC20(depositAmount);
        saveAsset.withdrawERC20(withdrawAmount);
        vm.stopPrank();

        vm.prank(alice);
        assertEq(saveAsset.getErc20SavingsBalance(), depositAmount - withdrawAmount);
    }
}