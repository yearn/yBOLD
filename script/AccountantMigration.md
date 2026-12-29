# yBOLD Accountant migration on Ethereum

**Rollout status** — The replacement and migration tests are ready for review. The deployment address is still unset in the RoboWoofy template. Deploying the contract leaves yBOLD on its original Accountant until the timelock executes the switch.

## What changed

| Component | Change |
| --- | --- |
| [Accountant](../src/periphery/Accountant.sol) | Restores the 1:1 backing shortfall before charging fees. Converts the remaining profit to a fee at the pre-report price, rounding down. |
| [YBoldAccountant](../src/periphery/YBoldAccountant.sol) | Registers mainnet yBOLD in the constructor. Adds permissionless `forwardFees()` with a fixed token and recipient. |
| [Foundry deployment](DeployYBoldAccountant.s.sol) | Deploys one contract and validates its bytecode, configuration, reward route and vault assumptions. |
| [RoboWoofy template](robowoofy/ybold_accountant.py) | Schedules and executes the same one-call timelock batch from the yChad Safe in two separate transactions. |
| [Fee tests](../src/test/AccountantPps.t.sol) and [migration tests](../src/test/AccountantMigration.t.sol) | Cover rounding, repeated reports, health checks, migration during a loss, reward collection, the timelock and rollback. |

VaultV3, the deposit guard, the strategies and st-yBOLD stay in place. Holders keep their shares and do not need to migrate.

## Why deposits can stay blocked

Start with 100 BOLD backing 100 yBOLD. A reported 20 BOLD loss drops the price per share (PPS) to 0.80. On a subsequent 40 BOLD gain, the first 20 BOLD restores the missing backing. The remaining 20 BOLD can fund rewards.

| After the gain report | Original Accountant | Replacement |
| --- | ---: | ---: |
| Fee returned to VaultV3 | 20 BOLD | 16 BOLD |
| Fee shares minted at 0.80 PPS | 25 yBOLD | 20 yBOLD |
| Assets / supply | 120 / 125 | 120 / 120 |
| PPS | 0.96 | 1.00 |
| Deposits | Blocked | Open |

[VaultV3 3.0.4](https://github.com/yearn/yearn-vaults-v3/blob/104a2b233bc6d43ba40720d68355b04d2dc31795/contracts/VaultV3.vy#L1191-L1202) rounds up when converting fees to shares at the pre-report price. With profit locking disabled and no protocol fee, the replacement returns a 16 BOLD fee in this example. The 20 shares minted are worth 20 BOLD after the report.

- When assets are below supply, the shortfall is `supply - assets`. A gain up to and including that amount incurs zero fees. A partial recovery keeps deposits blocked. An exact recovery restores parity.
- For a larger gain, the fee is `floor((gain - shortfall) × assets / supply)`. Rounding down ensures the vault mints at most the surplus in share units. Any rounding remainder stays with holders.
- When assets already cover supply, the Accountant continues to return the full gain as the fee. Existing gain and loss health checks still apply.

## Migration plan

| Step | Responsible party | Completion check |
| --- | --- | --- |
| 1. Rehearse | Reviewer | Fork tests pass and the deployment dry run contains only one contract creation. |
| 2. Deploy | Deployer | Record the receipt, verified address and runtime hash. The original Accountant remains active. |
| 3. Schedule | yChad Safe via RoboWoofy | Record the timelock operation ID and on-chain ready time. |
| 4. Prepare rewards | Keeper operator and SMS | Confirm forwarding runs before st-yBOLD reports and review outstanding health check overrides. |
| 5. Execute | yChad Safe via RoboWoofy | The same operation is ready, executes successfully and yBOLD points to the replacement. |
| 6. Verify | Keeper operator | Confirm the first fee distribution, then check deposits after full recovery. |

## Rehearse

Use the repository's pinned submodules, Foundry and an Ethereum archive RPC in `ETH_RPC_URL`. Run from the repository root.

```sh
forge test --match-contract AccountantPpsTest --fuzz-runs 2048
forge test --match-contract AccountantMigrationTest --fuzz-runs 2048 -vv
forge script script/DeployYBoldAccountant.s.sol:DeployYBoldAccountant --rpc-url "$ETH_RPC_URL"
```

The fee tests run locally. The migration tests fork block 26,720,360 and control the strategy valuation for each report. They exercise the deployed vault, deposit guard, timelock and Staker, including an early execution attempt and a successful user deposit after recovery. The deployment script checks current mainnet state. Stop if any check fails and review changes to roles, fee settings, profit locking, the deposit guard or reward routing.

The two suites contain 16 tests, including four fuzz tests (8,192 cases with the commands above). The Python flow was rehearsed on a local Anvil fork with Web3 adapters and signing disabled. Run both RoboWoofy dry runs in the multisig repository before proposing the corresponding transactions.

## Deploy with Foundry

1. Review the rehearsal, then run the deployment script with the approved deployer and `--broadcast --verify`. The only broadcast transaction creates `YBoldAccountant`. The constructor registers yBOLD, sets SMS as fee manager, fixes the original Accountant as recipient, and sets max gain to 0 and max loss to 10,000 bps. No separate setup transaction is needed. Deployment leaves the vault unchanged.
2. Take `NEW_ACCOUNTANT` from the confirmed receipt. Verify the source and compare the runtime code hash to the reviewed build. A simulated address is only a prediction. Recheck the deployment with the same source and compiler settings.

```sh
forge script script/DeployYBoldAccountant.s.sol:DeployYBoldAccountant \
  --sig 'validate(address)' "$NEW_ACCOUNTANT" --rpc-url "$ETH_RPC_URL"
```

## Switch with RoboWoofy

On Ethereum the yChad Safe (`0xFEB4acf3df3cDEA7399794D0869ef76A6EfAff52`) can schedule and execute operations on Yearn's timelock (`0x88Ba032be87d5EF1fbE87336B7090767F367BF73`). The timelock holds the vault's `ACCOUNTANT_MANAGER` role. Each Safe transaction targets the timelock. Its batch contains one zero-ETH call to yBOLD, `set_accountant(NEW_ACCOUNTANT)`.

1. In a reviewed `chief-multisig-officer` PR, place [the Python module](robowoofy/ybold_accountant.py) in `scripts/ybold_accountant.py`. Replace the zero address with the verified deployment. Check the pinned runtime hash against the reviewed artifact. Recheck any differences before proceeding.
2. Dry-run the scheduling function with the comment below. The existing `create_timelock_batch` helper reads the delay, schedules the operation, simulates execution on a fork snapshot and reverts the snapshot. Check the target, payload, zero value, zero predecessor, zero salt and operation ID.

```text
/robowoofy file=ybold_accountant fn=schedule_ybold_accountant network=eth send=false
```

3. After review, use the normal RoboWoofy proposal process. Record the operation ID and ready timestamp after the Safe executes the scheduling transaction on-chain. The delay was seven days at block 26,720,614. The clock starts when the scheduling transaction is mined.
4. Before execution, enable the keeper's `forwardFees()` step even when the original Accountant has a zero balance. Confirm SMS has no outstanding one-time health check overrides to recreate. Re-run the deployment validation. Use the same reviewed Python module and address for the execution PR.
5. Once the operation is ready, dry-run the execution function below. Compare its operation ID to the schedule, review and propose through RoboWoofy. If any configuration has changed, stop and review before signing.

```text
/robowoofy file=ybold_accountant fn=execute_ybold_accountant network=eth send=false
```

6. After execution, confirm `vault.accountant()` points to the replacement. Keep the original Accountant (`0x53acEBB9470Cfc9D231075154f5dcF1586A4c6fa`) registered with st-yBOLD as its recipient.

## Keeper changes and monitoring

[st-yBOLD](../src/Staker.sol) stores the original Accountant address immutably. Keep yBOLD registered on the original Accountant to simplify rollback. Its `distribute()` function works independently of that registration. After the switch, VaultV3 calls only the replacement's `report()`.

1. Process the strategy reports on yBOLD. VaultV3 mints fee shares to the replacement.
2. Call `forwardFees()` on the replacement. It transfers the entire yBOLD balance to the original Accountant. Anyone can trigger this step, including when the balance is zero.
3. Have the authorized keeper call `report()` on st-yBOLD. It collects both the forwarded shares and any rewards that were already pending. If forwarding was missed, run it before the next report.

### Post-migration checks

- The switch itself changes no balances. After full recovery, check `pricePerShare() >= 1e18` and `maxDeposit(receiver) > 0` for a valid receiver. Keep the deposit guard enabled throughout.
- Confirm the replacement balance clears after forwarding and the original balance clears after collection. Check st-yBOLD's yBOLD balance increased accordingly, allowing for any intervening transfers.

## Rollback

A rollback also requires a new timelock schedule and delayed execution. After verifying the original configuration, prepare a separate reviewed batch for `set_accountant(0x53acEBB9470Cfc9D231075154f5dcF1586A4c6fa)` on yBOLD. Forward any remaining replacement balance and collect it with st-yBOLD. This restores the previous fee behavior, including the recovery issue. It cannot reverse shares already minted.
