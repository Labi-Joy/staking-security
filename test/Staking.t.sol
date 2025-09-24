// SPDX-License-Identifier: SEE LICENSE IN LICENSE
pragma solidity ^0.8.26;

import  "forge-std/Test.sol";
import {StakingRewards, IERC20} from "src/StakingRewards.sol";
import {MockERC20} from "test/MockErc20.sol";

contract StakingTest is Test {
    StakingRewards staking;
    MockERC20 stakingToken;
    MockERC20 rewardToken;

    address owner = makeAddr("owner");
    address bob = makeAddr("bob");
    address dso = makeAddr("dso");

    function setUp() public {
        vm.startPrank(owner);
        stakingToken = new MockERC20();
        rewardToken = new MockERC20();
        staking = new StakingRewards(address(stakingToken), address(rewardToken));
        vm.stopPrank();
    }

    function test_alwaysPass() public {
        assertEq(staking.owner(), owner, "Wrong owner set");
        assertEq(address(staking.stakingToken()), address(stakingToken), "Wrong staking token address");
        assertEq(address(staking.rewardsToken()), address(rewardToken), "Wrong reward token address");

        assertTrue(true);
    }

    function test_cannot_stake_amount0() public {
        deal(address(stakingToken), bob, 10e18);
        // start prank to assume user is making subsequent calls
        vm.startPrank(bob);
        IERC20(address(stakingToken)).approve(address(staking), type(uint256).max);

        // we are expecting a revert if we deposit/stake zero
        vm.expectRevert("amount = 0");
        staking.stake(0);
        vm.stopPrank();
    }

    function test_can_stake_successfully() public {
        deal(address(stakingToken), bob, 10e18);
        // start prank to assume user is making subsequent calls
        vm.startPrank(bob);
        IERC20(address(stakingToken)).approve(address(staking), type(uint256).max);
        uint256 _totalSupplyBeforeStaking = staking.totalSupply();
        staking.stake(5e18);
        assertEq(staking.balanceOf(bob), 5e18, "Amounts do not match");
        assertEq(staking.totalSupply(), _totalSupplyBeforeStaking + 5e18, "totalsupply didnt update correctly");
    }

    function  test_cannot_withdraw_amount0() public {
        vm.prank(bob);
        vm.expectRevert("amount = 0");
        staking.withdraw(0);
    }

    function test_can_withdraw_deposited_amount() public {
        test_can_stake_successfully();

        uint256 userStakebefore = staking.balanceOf(bob);
        uint256 totalSupplyBefore = staking.totalSupply();
        staking.withdraw(2e18);
        assertEq(staking.balanceOf(bob), userStakebefore - 2e18, "Balance didnt update correctly");
        assertLt(staking.totalSupply(), totalSupplyBefore, "total supply didnt update correctly");

    }

    function test_notify_Rewards() public {
        // check that it reverts if non owner tried to set duration
        vm.expectRevert("not authorized");
        staking.setRewardsDuration(1 weeks);

        // simulate owner calls setReward successfully
        vm.prank(owner);
        staking.setRewardsDuration(1 weeks);
        assertEq(staking.duration(), 1 weeks, "duration not updated correctly");
        // log block.timestamp
        console.log("current time", block.timestamp);
        // move time foward 
        vm.warp(block.timestamp + 200);
        // notify rewards 
        deal(address(rewardToken), owner, 100 ether);
        vm.startPrank(owner); 
        IERC20(address(rewardToken)).transfer(address(staking), 100 ether);
        
        // trigger revert
        vm.expectRevert("reward rate = 0");
        staking.notifyRewardAmount(1);
    
        // trigger second revert
        vm.expectRevert("reward amount > balance");
        staking.notifyRewardAmount(200 ether);

        // trigger first type of flow success
        staking.notifyRewardAmount(100 ether);
        assertEq(staking.rewardRate(), uint256(100 ether)/uint256(1 weeks));
        assertEq(staking.finishAt(), uint256(block.timestamp) + uint256(1 weeks));
        assertEq(staking.updatedAt(), block.timestamp);
    
        // trigger setRewards distribution revert
        vm.expectRevert("reward duration not finished");
        staking.setRewardsDuration(1 weeks);
    
    }

//what i added
    function test_getReward() public {
        // First stake some tokens and set up rewards
        deal(address(stakingToken), bob, 10e18);
        vm.startPrank(bob);
        IERC20(address(stakingToken)).approve(address(staking), type(uint256).max);
        staking.stake(5e18);
        vm.stopPrank();

        // Set up rewards
        vm.prank(owner);
        staking.setRewardsDuration(1 weeks);
        deal(address(rewardToken), owner, 100 ether);
        vm.startPrank(owner);
        IERC20(address(rewardToken)).transfer(address(staking), 100 ether);
        staking.notifyRewardAmount(100 ether);
        vm.stopPrank();

        // Fast forward time to accumulate rewards
        vm.warp(block.timestamp + 1 days);

        // Check earned rewards before claiming
        uint256 earnedBefore = staking.earned(bob);
        assertTrue(earnedBefore > 0, "Should have earned rewards");

        // Claim rewards
        vm.prank(bob);
        staking.getReward();

        // Check that rewards were transferred
        assertEq(staking.rewards(bob), 0, "User rewards should be zero after claiming");
        assertTrue(IERC20(address(rewardToken)).balanceOf(bob) > 0, "User should have received reward tokens");
    }

    function test_getReward_withZeroRewards() public {
        // Test getReward when user has no rewards
        vm.prank(bob);
        staking.getReward(); // Should not revert, just do nothing
        assertEq(staking.rewards(bob), 0, "User rewards should remain zero");
    }

    function test_earned_calculation() public {
        // Stake tokens
        deal(address(stakingToken), bob, 10e18);
        vm.startPrank(bob);
        IERC20(address(stakingToken)).approve(address(staking), type(uint256).max);
        staking.stake(5e18);
        vm.stopPrank();

        // Set up rewards
        vm.prank(owner);
        staking.setRewardsDuration(1 weeks);
        deal(address(rewardToken), owner, 100 ether);
        vm.startPrank(owner);
        IERC20(address(rewardToken)).transfer(address(staking), 100 ether);
        staking.notifyRewardAmount(100 ether);
        vm.stopPrank();

        // Fast forward time
        vm.warp(block.timestamp + 1 days);

        // Check earned calculation
        uint256 earned = staking.earned(bob);
        assertTrue(earned > 0, "Should have earned rewards");
    }

    function test_rewardPerToken_withZeroSupply() public {
        // Test rewardPerToken when totalSupply is 0
        uint256 rewardPerToken = staking.rewardPerToken();
        assertEq(rewardPerToken, staking.rewardPerTokenStored(), "Should return stored value when supply is 0");
    }

    function test_lastTimeRewardApplicable() public {
        // Test when finishAt is in the future
        vm.prank(owner);
        staking.setRewardsDuration(1 weeks);
        deal(address(rewardToken), owner, 100 ether);
        vm.startPrank(owner);
        IERC20(address(rewardToken)).transfer(address(staking), 100 ether);
        staking.notifyRewardAmount(100 ether);
        vm.stopPrank();

        uint256 lastTime = staking.lastTimeRewardApplicable();
        assertEq(lastTime, block.timestamp, "Should return current timestamp when finishAt is in future");

        // Fast forward past finishAt
        vm.warp(block.timestamp + 1 weeks + 1);
        lastTime = staking.lastTimeRewardApplicable();
        assertEq(lastTime, staking.finishAt(), "Should return finishAt when current time is past finishAt");
    }

    function test_withdraw_insufficientBalance() public {
        // Try to withdraw more than staked
        deal(address(stakingToken), bob, 10e18);
        vm.startPrank(bob);
        IERC20(address(stakingToken)).approve(address(staking), type(uint256).max);
        staking.stake(5e18);
        
        // Try to withdraw more than balance
        vm.expectRevert();
        staking.withdraw(10e18);
        vm.stopPrank();
    }

    function test_stake_insufficientAllowance() public {
        // Try to stake without approval
        deal(address(stakingToken), bob, 10e18);
        vm.prank(bob);
        vm.expectRevert();
        staking.stake(5e18);
    }

    function test_notifyRewardAmount_remainingRewards() public {
        // Set up initial rewards
        vm.prank(owner);
        staking.setRewardsDuration(1 weeks);
        deal(address(rewardToken), owner, 200 ether);
        vm.startPrank(owner);
        IERC20(address(rewardToken)).transfer(address(staking), 200 ether);
        staking.notifyRewardAmount(100 ether);
        vm.stopPrank();

        // Fast forward half way through duration
        vm.warp(block.timestamp + 3.5 days);

        // Add more rewards (should calculate remaining rewards)
        deal(address(rewardToken), owner, 50 ether);
        vm.startPrank(owner);
        IERC20(address(rewardToken)).transfer(address(staking), 50 ether);
        staking.notifyRewardAmount(50 ether);
        vm.stopPrank();

        // Verify new finish time
        assertEq(staking.finishAt(), block.timestamp + 1 weeks, "Finish time should be updated");
    }

    function test_updateReward_modifier_withZeroAccount() public {
        // Test updateReward modifier with address(0) - should not update user rewards
        vm.prank(owner);
        staking.setRewardsDuration(1 weeks);
        deal(address(rewardToken), owner, 100 ether);
        vm.startPrank(owner);
        IERC20(address(rewardToken)).transfer(address(staking), 100 ether);
        staking.notifyRewardAmount(100 ether); // This calls updateReward(address(0))
        vm.stopPrank();
    }

    function test_min_function() public {
        // Test the private _min function indirectly through lastTimeRewardApplicable
        vm.prank(owner);
        staking.setRewardsDuration(1 weeks);
        deal(address(rewardToken), owner, 100 ether);
        vm.startPrank(owner);
        IERC20(address(rewardToken)).transfer(address(staking), 100 ether);
        staking.notifyRewardAmount(100 ether);
        vm.stopPrank();

        // Test when block.timestamp < finishAt
        uint256 result1 = staking.lastTimeRewardApplicable();
        assertEq(result1, block.timestamp, "Should return block.timestamp when it's smaller");

        // Test when block.timestamp > finishAt
        vm.warp(block.timestamp + 1 weeks + 1);
        uint256 result2 = staking.lastTimeRewardApplicable();
        assertEq(result2, staking.finishAt(), "Should return finishAt when it's smaller");
    }


}