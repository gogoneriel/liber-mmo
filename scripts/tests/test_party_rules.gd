extends RefCounted
## Mixed-nation party: invite, kick, leave, promotion, shared tower gate, war frames.


static func run() -> Dictionary:
	var failures: Array[String] = []
	var parties := {}

	var inv := PartyRules.invite(parties, "p1", "Ana", "aethor", "paladin", "p2", "Bia", "uni", "archer", 5)
	if not bool(inv["ok"]):
		failures.append("a mixed-nation invite should succeed: %s" % str(inv["error"]))
	parties = inv["parties"]
	var pid := str((inv["party"] as Dictionary).get("id", ""))
	if str((parties[pid] as Dictionary).get("leader_key", "")) != "p1":
		failures.append("the inviter becomes the leader")

	var acc2 := PartyRules.accept(parties, "p2", pid, "Bia", "uni", "archer", 10)
	if not bool(acc2["ok"]):
		failures.append("accept should add the invited member")
	parties = acc2["parties"]
	var early := PartyRules.admission(parties, PartyRules.SHARED_PORT, "p2")
	if not bool(early["ok"]):
		failures.append("a party member may join the open shared Tower")
	if bool(early.get("claim", false)):
		failures.append("a non-leader join should not claim the party ready mark")

	var inv3 := PartyRules.invite(parties, "p1", "Ana", "aethor", "paladin", "p3", "Cai", "drakhar", "warrior", 12)
	parties = inv3["parties"]
	var acc3 := PartyRules.accept(parties, "p3", pid, "Cai", "drakhar", "warrior", 20)
	parties = acc3["parties"]

	var kick_no := PartyRules.kick(parties, "p2", "p3")
	if bool(kick_no["ok"]) or str(kick_no["error"]) != "no_permission":
		failures.append("only the leader can kick")
	var kick_ok := PartyRules.kick(parties, "p1", "p3")
	if not bool(kick_ok["ok"]):
		failures.append("the leader should kick a member")
	parties = kick_ok["parties"]
	if PartyRules.find_member_party_id(parties, "p3") != "":
		failures.append("a kicked member leaves the party")

	var back := PartyRules.invite(parties, "p1", "Ana", "aethor", "paladin", "p3", "Cai", "drakhar", "warrior", 21)
	parties = back["parties"]
	var acc_back := PartyRules.accept(parties, "p3", pid, "Cai", "drakhar", "warrior", 30)
	parties = acc_back["parties"]
	# p2 joined at 10, p3 at 30. The leader leaving promotes the oldest.
	var left := PartyRules.leave(parties, "p1")
	if not bool(left["ok"]) or bool(left.get("disbanded", false)):
		failures.append("the leader leaving a party of three should promote, not disband")
	parties = left["parties"]
	if str((parties[pid] as Dictionary).get("leader_key", "")) != "p2":
		failures.append("the oldest member should become leader")

	var solo := PartyRules.leave(parties, "p3")
	parties = solo["parties"]
	var dis := PartyRules.leave(parties, "p2")
	if not bool(dis["ok"]) or not bool(dis.get("disbanded", false)):
		failures.append("the last member leaving should disband the party")
	parties = dis["parties"]
	if not parties.is_empty():
		failures.append("a disbanded party is removed")

	parties = {}
	var leader := "L0"
	var first := PartyRules.invite(parties, leader, "Lead", "aethor", "paladin", "M0", "Mem", "uni", "archer", 1)
	parties = first["parties"]
	parties = PartyRules.accept(parties, "M0", str((first["party"] as Dictionary)["id"]), "Mem", "uni", "archer", 2)["parties"]
	for n in range(1, 5):
		var add := PartyRules.invite(parties, leader, "Lead", "aethor", "paladin", "M%d" % n, "Mem%d" % n, "drakhar", "warrior", 10 + n)
		parties = add["parties"]
		var joined := PartyRules.accept(parties, "M%d" % n, str((add["party"] as Dictionary)["id"]), "Mem%d" % n, "drakhar", "warrior", 20 + n)
		parties = joined["parties"]
	var seventh := PartyRules.invite(parties, leader, "Lead", "aethor", "paladin", "M5", "Mem5", "uni", "black_mage", 40)
	if bool(seventh["ok"]) or str(seventh["error"]) != "party_full":
		failures.append("the seventh member must be party_full, got %s" % str(seventh["error"]))

	# Shared Tower: many parties all mark the same port.
	parties = {}
	for i in 3:
		var lk := "L%d" % i
		var made := PartyRules.invite(parties, lk, "Lead%d" % i, "aethor", "paladin", "T%d" % i, "T", "uni", "archer", 100 + i)
		if not bool(made["ok"]):
			failures.append("shared tower invite %d failed" % i)
			break
		parties = made["parties"]
		parties = PartyRules.accept(parties, "T%d" % i, str((made["party"] as Dictionary)["id"]), "T", "uni", "archer", 110 + i)["parties"]
		var reserved := PartyRules.reserve_room(parties, lk)
		if not bool(reserved["ok"]) or int(reserved["port"]) != PartyRules.SHARED_PORT:
			failures.append("party %d should open shared port %d" % [i, PartyRules.SHARED_PORT])
			break
		parties = reserved["parties"]

	# Open Tower: solo leaders may mark ready; anyone may join shared port.
	var alone := {}
	var alone_inv := PartyRules.invite(alone, "s1", "Solo", "uni", "assassin", "s2", "Pal", "aethor", "paladin", 1)
	alone = alone_inv["parties"]
	var solo_ready := PartyRules.reserve_room(alone, "s1")
	if not bool(solo_ready["ok"]) or int(solo_ready["port"]) != PartyRules.SHARED_PORT:
		failures.append("a solo leader may open the shared Tower, got %s" % str(solo_ready.get("error", "")))

	var stranger := PartyRules.can_join_room(parties, PartyRules.SHARED_PORT, "nobody")
	if not bool(stranger["ok"]):
		failures.append("a stranger may join the open shared Tower")
	var member := PartyRules.can_join_room(parties, PartyRules.SHARED_PORT, "L0")
	if not bool(member["ok"]):
		failures.append("a ready party leader can join the shared Tower")
	var bad_port := PartyRules.can_join_room(parties, 7799, "nobody")
	if bool(bad_port["ok"]) or str(bad_port["error"]) != "tower_closed":
		failures.append("a non-shared port must be tower_closed, got %s" % str(bad_port.get("error", "")))

	var claim_parties := {}
	var claim_inv := PartyRules.invite(claim_parties, "c1", "Cara", "uni", "white_mage", "c2", "Dan", "aethor", "assassin", 3)
	claim_parties = claim_inv["parties"]
	var claim_id := str((claim_inv["party"] as Dictionary)["id"])
	claim_parties = PartyRules.accept(claim_parties, "c2", claim_id, "Dan", "aethor", "assassin", 4)["parties"]
	var claimed := PartyRules.admission(claim_parties, PartyRules.SHARED_PORT, "c1")
	if not bool(claimed["ok"]) or not bool(claimed["claim"]):
		failures.append("a leader joining the shared Tower should mark it ready")
	if int((claimed["parties"][claim_id] as Dictionary).get("room_port", 0)) != PartyRules.SHARED_PORT:
		failures.append("the shared port is stored on the party")

	if not PartyRules.frames_visible(true, "em_jogo"):
		failures.append("tower frames stay visible during the tower run")
	if not PartyRules.frames_visible(false, "aguardando"):
		failures.append("castle frames are visible in peacetime")
	if PartyRules.frames_visible(false, "em_jogo") or PartyRules.frames_visible(false, "encerrada"):
		failures.append("war frames hide while the nations are fighting")

	var pd := {}
	var pd_inv := PartyRules.invite(pd, "l1", "Leo", "aethor", "paladin", "m1", "Mia", "uni", "archer", 50)
	pd = pd_inv["parties"]
	var pd_id := str((pd_inv["party"] as Dictionary)["id"])
	pd = PartyRules.accept(pd, "m1", pd_id, "Mia", "uni", "archer", 55)["parties"]
	pd = PartyRules.reserve_room(pd, "l1")["parties"]
	var promo_no := PartyRules.promote(pd, "m1", "l1")
	if bool(promo_no["ok"]) or str(promo_no["error"]) != "no_permission":
		failures.append("non-leader cannot promote")
	var promo_ok := PartyRules.promote(pd, "l1", "m1")
	if not bool(promo_ok["ok"]):
		failures.append("leader should promote an existing member")
	pd = promo_ok["parties"]
	if str((pd[pd_id] as Dictionary).get("leader_key", "")) != "m1":
		failures.append("promoted member must become leader")
	var disband_no := PartyRules.disband(pd, "l1")
	if bool(disband_no["ok"]) or str(disband_no["error"]) != "no_permission":
		failures.append("former leader cannot disband after transferring leadership")
	var disband_ok := PartyRules.disband(pd, "m1")
	if not bool(disband_ok["ok"]) or not (disband_ok["parties"] as Dictionary).is_empty():
		failures.append("new leader should disband the whole party")

	# Two Tower servers: UDP 7778 PvE, UDP 7779 PvP. Nothing else is valid.
	if not PartyRules.valid_port(7778) or not PartyRules.valid_port(7779):
		failures.append("7778 and 7779 must both be valid Tower ports")
	if PartyRules.valid_port(7777) or PartyRules.valid_port(7780):
		failures.append("only the two Tower ports are valid")
	if PartyRules.is_pvp_port(7778) or not PartyRules.is_pvp_port(7779):
		failures.append("7779 alone is the PvP port")

	# PvP parties are same-nation only; PvE parties stay open to every nation.
	var pvp := {}
	var same_inv := PartyRules.invite(pvp, "a1", "Ana", "aethor", "paladin", "a2", "Ari", "aethor", "archer", 1, true)
	if not bool(same_inv["ok"]):
		failures.append("same-nation invite should pass on the PvP Tower")
	var mixed_inv := PartyRules.invite(pvp, "a1", "Ana", "aethor", "paladin", "b1", "Bru", "uni", "archer", 2, true)
	if bool(mixed_inv["ok"]) or str(mixed_inv["error"]) != "party_pvp_same_nation":
		failures.append("cross-nation invite must fail on the PvP Tower")
	var open_inv := PartyRules.invite(pvp, "a1", "Ana", "aethor", "paladin", "b1", "Bru", "uni", "archer", 2, false)
	if not bool(open_inv["ok"]):
		failures.append("cross-nation invite must stay open on the PvE Tower")
	var mixed_id := str((open_inv["party"] as Dictionary)["id"])
	var mixed_acc := PartyRules.accept(open_inv["parties"], "b1", mixed_id, "Bru", "uni", "archer", 3, true)
	if bool(mixed_acc["ok"]) or str(mixed_acc["error"]) != "party_pvp_same_nation":
		failures.append("cross-nation accept must fail on the PvP Tower")
	var mixed_party: Dictionary = (open_inv["parties"] as Dictionary)
	mixed_party = PartyRules.accept(mixed_party, "b1", mixed_id, "Bru", "uni", "archer", 3)["parties"]
	var mixed_pvp := PartyRules.reserve_room(mixed_party, "a1", PartyRules.PVP_PORT)
	if bool(mixed_pvp["ok"]) or str(mixed_pvp["error"]) != "party_pvp_same_nation":
		failures.append("a mixed-nation party cannot reserve the PvP Tower")
	if not bool(PartyRules.reserve_room(mixed_party, "a1", PartyRules.SHARED_PORT)["ok"]):
		failures.append("a mixed-nation party can reserve the PvE Tower")
	var mixed_gate := PartyRules.admission(mixed_party, PartyRules.PVP_PORT, "b1")
	if bool(mixed_gate["ok"]) or str(mixed_gate["error"]) != "tower_pvp_mixed_party":
		failures.append("a mixed-nation party member is turned away at the PvP gate")
	if not bool(PartyRules.admission(mixed_party, PartyRules.SHARED_PORT, "b1")["ok"]):
		failures.append("a mixed-nation party member enters the PvE gate")
	if not bool(PartyRules.admission({}, PartyRules.PVP_PORT, "solo")["ok"]):
		failures.append("a solo climber enters the PvP gate")
	var same_party: Dictionary = same_inv["parties"]
	same_party = PartyRules.accept(same_party, "a2", str((same_inv["party"] as Dictionary)["id"]), "Ari", "aethor", "archer", 4, true)["parties"]
	var same_pvp := PartyRules.reserve_room(same_party, "a1", PartyRules.PVP_PORT)
	if not bool(same_pvp["ok"]) or int(same_pvp["port"]) != 7779:
		failures.append("a same-nation party reserves the PvP Tower on 7779")

	return {"pass": failures.is_empty(), "failures": failures}
