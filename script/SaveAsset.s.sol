// SPDX-License-Identifier: MIT
pragma solidity ^0.8.3;

import {Script, console} from "forge-std/Script.sol";
import {SaveAsset} from "../src/SaveAsset.sol";
import {MockERC20} from "../src/MockERC20.sol";

contract SaveAssetScript is Script {
    function run() public {
        vm.startBroadcast(vm.envUint("PRIVATE_KEY"));

        MockERC20 token = new MockERC20();
        SaveAsset saveAsset = new SaveAsset(address(token));

        console.log("MockERC20 deployed at:", address(token));
        console.log("SaveAsset deployed at:", address(saveAsset));

        vm.stopBroadcast();
    }
}