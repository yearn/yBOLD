"""For chief-multisig-officer/scripts/ybold_accountant.py on Ethereum."""

from brownie import ZERO_ADDRESS, chain, interface, web3
from scripts.ychad import create_timelock_batch, safe, sign
from yearn.v3_constants import ROLES, TIME_LOCK, chad

VAULT = "0x9F4330700a36B29952869fac9b33f45EEdd8A3d8"
LEGACY = "0x53acEBB9470Cfc9D231075154f5dcF1586A4c6fa"
STAKER = "0x23346B04a7f55b8760E5860AA5A77383D63491cD"
SMS = "0x16388463d60FFE0661Cf7F1f31a7D658aC790ff7"
TIMELOCK = "0x88Ba032be87d5EF1fbE87336B7090767F367BF73"
ZERO_BYTES32 = "0x" + "00" * 32

# Fill in the confirmed deployment address in the multisig PR before scheduling.
NEW_ACCOUNTANT = ZERO_ADDRESS
RUNTIME_HASH = bytes.fromhex("bce047d8ffc4b174831ca60b31cb4230c0d57c7b96f964f92e51000ee104c7f4")


def _batch():
    assert chain.id == 1 and safe.address == chad
    assert TIME_LOCK.address == TIMELOCK
    assert NEW_ACCOUNTANT != ZERO_ADDRESS, "Set the verified deployment address"
    assert web3.keccak(web3.eth.get_code(NEW_ACCOUNTANT)) == RUNTIME_HASH

    vault = interface.VaultV3(VAULT)
    old = interface.Accountant(LEGACY)
    new = interface.Accountant(NEW_ACCOUNTANT)
    assert vault.accountant() == LEGACY
    assert vault.roles(TIMELOCK) & ROLES.ACCOUNTANT_MANAGER
    assert vault.profitMaxUnlockTime() == 0 and vault.balanceOf(VAULT) == 0
    assert vault.deposit_limit_module() == "0x746C238E34a6dBFE1d35d50471467Bd7Bf898f62"
    assert interface.VaultFactory(vault.FACTORY()).protocol_fee_config(VAULT)[0] == 0
    assert new.vaults(VAULT) and new.feeRecipient() == LEGACY
    assert old.feeRecipient() == STAKER
    assert new.feeManager() == old.feeManager() == SMS
    assert new.futureFeeManager() == ZERO_ADDRESS and new.vaultManager() == old.vaultManager()

    # The generic Accountant ABI expects seven fields. yBOLD returns maxGain, maxLoss and custom.
    call = new.getVaultConfig.encode_input(VAULT)
    for address in (LEGACY, NEW_ACCOUNTANT):
        config = web3.eth.call({"to": address, "data": call})
        assert len(config) == 96 and config[:64] == bytes(32) + (10_000).to_bytes(32, "big")

    return [VAULT], [0], [vault.set_accountant.encode_input(NEW_ACCOUNTANT)]


@sign
def schedule_ybold_accountant():
    targets, values, payloads = _batch()
    # The existing helper reads getMinDelay() and rehearses execution on a snapshot.
    create_timelock_batch(targets, values, payloads)


@sign
def execute_ybold_accountant():
    args = (*_batch(), ZERO_BYTES32, ZERO_BYTES32)
    operation = TIME_LOCK.hashOperationBatch(*args)
    print(f"Timelock operation {operation}")
    assert TIME_LOCK.isOperationReady(operation), "Batch not ready"
    TIME_LOCK.executeBatch(*args)
    assert TIME_LOCK.isOperationDone(operation)
    assert interface.VaultV3(VAULT).accountant() == NEW_ACCOUNTANT
