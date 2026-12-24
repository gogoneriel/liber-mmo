extends RefCounted
## WalletNftSyncRules & ServerStore live onchain NFT snapshot tests.


static func _make_verified(sleth: int, nfts: Array, price: int = 134) -> Dictionary:
	return {
		"ok": true,
		"error": "",
		"wallet": "0x65b5de0251f553b2208762a4724303e750294d96",
		"sleth": sleth,
		"sleth_price_cents": price,
		"nfts": nfts,
	}


static func run() -> Dictionary:
	var failures: Array[String] = []

	# 1. Exact user scenario: off-chain +5 equipped (no token_id), then minted &
	# refined to +7 Ether (NFT #1, 5.2 sLETH, locked=true). Must replace +5 with
	# NFT #1 in equipped (zero duplication) and emit "awakened".
	var offchain_p5 := EthRelicRules.new_relic(5, "")
	var claim_p7 := _make_verified(5712, [
		{"id": "1", "lv": 7, "el": "ether", "ss": 520, "locked": true},
	])
	var r1 := WalletNftSyncRules.reconcile_relic_bag(offchain_p5, [], claim_p7, [])
	if not bool(r1.get("changed", false)):
		failures.append("legacy +5 -> NFT #1 +7 Ether must report changed=true")
	if str(r1.get("event_kind", "")) != "awakened":
		failures.append("legacy +5 -> +7 Ether must emit awakened, got: " + str(r1.get("event_kind", "")))
	var eq1: Dictionary = r1.get("equipped", {})
	if str(eq1.get("token_id", "")) != "1" or EthRelicRules.refine_level(eq1) != 7 or EthRelicRules.relic_element(eq1) != "earth":
		failures.append("equipped must become NFT #1 +7 earth (migrated from ether), got: " + str(eq1))
	if EthRelicRules.stored_sleth(eq1) != 520:
		failures.append("stored sLETH must be 520 (5.2 sLETH), got: " + str(EthRelicRules.stored_sleth(eq1)))
	if (r1.get("spares", []) as Array).size() != 0:
		failures.append("off-chain +5 must not duplicate into spares, got: " + str(r1.get("spares", [])))

	# 2. Idempotency: reconciling the exact same state again must not fire events.
	var r2 := WalletNftSyncRules.reconcile_relic_bag(eq1, [], claim_p7, [])
	if bool(r2.get("changed", true)) or str(r2.get("event_kind", "")) != "":
		failures.append("idempotent re-sync must have changed=false and empty event_kind")

	# 3. Live in-place refine upgrade: +7 Ether -> +8 Ether (5.4 sLETH).
	var claim_p8 := _make_verified(5612, [
		{"id": "1", "lv": 8, "el": "ether", "ss": 540, "locked": true},
	])
	var r3 := WalletNftSyncRules.reconcile_relic_bag(eq1, [], claim_p8, [])
	if not bool(r3.get("changed", false)) or str(r3.get("event_kind", "")) != "upgraded":
		failures.append("+7 -> +8 upgrade must emit changed=true and event_kind=upgraded")
	if int(r3.get("old_refine", 0)) != 7 or int(r3.get("new_refine", 0)) != 8:
		failures.append("upgrade diff must report old_refine=7, new_refine=8")

	# 4. Exact mint_item_id match retires off-chain +5 even if NFT is currently unlocked.
	var tagged_p5 := EthRelicRules.new_relic(5, "")
	tagged_p5["mint_item_id"] = "0xwallet:c1:1700000000:42"
	var claim_unlocked := _make_verified(5712, [
		{"id": "1", "lv": 7, "el": "ether", "ss": 520, "locked": false},
	])
	var r4 := WalletNftSyncRules.reconcile_relic_bag(tagged_p5, [], claim_unlocked, ["0xwallet:c1:1700000000:42"])
	if EthRelicRules.has_relic(r4.get("equipped", {})):
		failures.append("minted off-chain +5 must be retired when mint_item_id is in minted_keys")
	if int(r4.get("unlocked_count", 0)) != 1:
		failures.append("unlocked_count must be 1 for unlocked wallet NFT")

	# 5. Unlocking a previously equipped onchain NFT removes it and emits "removed".
	var r5 := WalletNftSyncRules.reconcile_relic_bag(eq1, [], claim_unlocked, [])
	if EthRelicRules.has_relic(r5.get("equipped", {})):
		failures.append("unlocked NFT #1 must be removed from equipped slot")
	if str(r5.get("event_kind", "")) != "removed":
		failures.append("unlocking equipped NFT must emit event_kind=removed")

	# 6. Multi-character sharing: fresh character with empty slot equips highest-level NFT.
	var claim_multi := _make_verified(1000, [
		{"id": "1", "lv": 6, "el": "", "ss": 100, "locked": true},
		{"id": "2", "lv": 9, "el": "fire", "ss": 240, "locked": true},
	])
	var r6 := WalletNftSyncRules.reconcile_relic_bag({}, [], claim_multi, [])
	var eq6: Dictionary = r6.get("equipped", {})
	var sp6: Array = r6.get("spares", [])
	if str(eq6.get("token_id", "")) != "2" or EthRelicRules.refine_level(eq6) != 9:
		failures.append("fresh character must auto-equip strongest locked NFT (#2 +9), got: " + str(eq6))
	if sp6.size() != 1 or str((sp6[0] as Dictionary).get("token_id", "")) != "1":
		failures.append("secondary locked NFT (#1 +6) must go to spares, got: " + str(sp6))

	# 7. Unminted off-chain +5 stays intact when wallet has no locked NFTs and no matching minted_keys.
	var claim_empty := _make_verified(500, [])
	var r7 := WalletNftSyncRules.reconcile_relic_bag(offchain_p5, [], claim_empty, [])
	if EthRelicRules.refine_level(r7.get("equipped", {})) != 5 or bool(r7.get("changed", true)):
		failures.append("unminted off-chain +5 must remain untouched when wallet has 0 locked NFTs")

	# 7b. Legacy pre-onchain un-ID'd spares with refine > 5 or sleth > 0 are pruned
	# when the wallet holds a locked onchain NFT, while regular +0..+5 spares stay intact.
	var eq_nft1 := EthRelicRules.new_relic(9, "air", 3520, "1")
	var legacy_phantom := EthRelicRules.new_relic(9, "earth", 740)
	var legacy_sleth_p5 := EthRelicRules.new_relic(5, "", 160)
	var regular_p4 := EthRelicRules.new_relic(4, "")
	var regular_p5 := EthRelicRules.new_relic(5, "")
	var claim_nft1_air := _make_verified(1000, [
		{"id": "1", "lv": 9, "el": "air", "ss": 3520, "locked": true},
	])
	var r7b := WalletNftSyncRules.reconcile_relic_bag(
		eq_nft1,
		[legacy_phantom, legacy_sleth_p5, regular_p4, regular_p5],
		claim_nft1_air,
		[]
	)
	var sp7b: Array = r7b.get("spares", [])
	if not bool(r7b.get("changed", false)) or sp7b.size() != 2:
		failures.append("locked-NFT wallet must prune legacy >+5/sleth>0 spares and keep +0..+5 clean spares, got: " + str(sp7b))
	elif EthRelicRules.refine_level(sp7b[0] as Dictionary) != 4 or EthRelicRules.refine_level(sp7b[1] as Dictionary) != 5:
		failures.append("clean off-chain +4 and +5 spares must stay in order, got: " + str(sp7b))
	# Same legacy spare on a wallet with 0 locked NFTs is untouched.
	var r7c := WalletNftSyncRules.reconcile_relic_bag({}, [legacy_phantom], claim_empty, [])
	if (r7c.get("spares", []) as Array).size() != 1:
		failures.append("wallet without locked NFTs must not prune legacy spares")

	# 8. ServerStore ConfigFile snapshot & sync request round-trip (Gate-1 clean).
	var store := ServerStore.new()
	store.wallet_nfts_path = "user://test_wallet_nfts_unit.cfg"
	store.wallet_sync_req_path = "user://test_wallet_sync_req_unit.cfg"
	var wallet := "0x65b5de0251f553b2208762a4724303e750294d96"
	store.request_wallet_nft_sync(wallet, 1766091234)
	var req_cfg := ConfigFile.new()
	if req_cfg.load(store.wallet_sync_req_path) != OK:
		failures.append("request_wallet_nft_sync must write readable ConfigFile")
	else:
		var req_val: Variant = req_cfg.get_value("requests", wallet, {})
		if typeof(req_val) != TYPE_DICTIONARY or int((req_val as Dictionary).get("requested_at", 0)) != 1766091234:
			failures.append("request_wallet_nft_sync must persist requested_at timestamp")

	var snap_cfg := ConfigFile.new()
	snap_cfg.set_value("wallets", wallet, {
		"claim": "v1.abc.def",
		"synced_at": 1766091300,
		"minted_keys": ["k1", "k2"],
	})
	snap_cfg.save(store.wallet_nfts_path)
	var snap := store.read_wallet_nft_snapshot(wallet)
	if str(snap.get("claim", "")) != "v1.abc.def" or int(snap.get("synced_at", 0)) != 1766091300:
		failures.append("read_wallet_nft_snapshot must read claim and synced_at, got: " + str(snap))
	if (snap.get("minted_keys", []) as Array).size() != 2:
		failures.append("read_wallet_nft_snapshot must read minted_keys array")

	return {"pass": failures.is_empty(), "failures": failures}
