extends RefCounted
## Mixed-nation party: invite, kick, leave, promotion, tower reserve, war frames.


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
	var early := PartyRules.admission(parties, 7778, "p2")
	if bool(early["ok"]) or str(early["error"]) != "party_wait_leader":
		failures.append("a member cannot open a tower room before the leader reserves one")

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
	PartyRules.accept(parties, "M0", str((first["party"] as Dictionary)["id"]), "Mem", "uni", "archer", 2)
	parties = PartyRules.accept(parties, "M0", str((first["party"] as Dictionary)["id"]), "Mem", "uni", "archer", 2)["parties"]
	for n in range(1, 5):
		var add := PartyRules.invite(parties, leader, "Lead", "aethor", "paladin", "M%d" % n, "Mem%d" % n, "drakhar", "warrior", 10 + n)
		parties = add["parties"]
		var joined := PartyRules.accept(parties, "M%d" % n, str((add["party"] as Dictionary)["id"]), "Mem%d" % n, "drakhar", "warrior", 20 + n)
		parties = joined["parties"]
	var seventh := PartyRules.invite(parties, leader, "Lead", "aethor", "paladin", "M5", "Mem5", "uni", "black_mage", 40)
	if bool(seventh["ok"]) or str(seventh["error"]) != "party_full":
		failures.append("the seventh member must be party_full, got %s" % str(seventh["error"]))

	parties = {}
	for i in PartyRules.PORT_COUNT:
		var lk := "L%d" % i
		var made := PartyRules.invite(parties, lk, "Lead%d" % i, "aethor", "paladin", "T%d" % i, "T", "uni", "archer", 100 + i)
		if not bool(made["ok"]):
			failures.append("reserve setup invite %d failed" % i)
			break
		parties = made["parties"]
		var reserved := PartyRules.reserve_room(parties, lk)
		if not bool(reserved["ok"]) or int(reserved["port"]) != PartyRules.PORT_START + i:
			failures.append("party %d should reserve port %d, got %s" % [i, PartyRules.PORT_START + i, str(reserved.get("port", 0))])
			break
		parties = reserved["parties"]
	var extra := PartyRules.invite(parties, "Lx", "Extra", "drakhar", "warrior", "Tx", "T", "uni", "archer", 200)
	parties = extra["parties"]
	var none := PartyRules.reserve_room(parties, "Lx")
	if bool(none["ok"]) or str(none["error"]) != "no_tower_room":
		failures.append("a 13th reservation must be no_tower_room")

	var stranger := PartyRules.can_join_room(parties, PartyRules.PORT_START, "nobody")
	if bool(stranger["ok"]) or str(stranger["error"]) != "tower_party_reserved":
		failures.append("a stranger must be rejected from a reserved port")
	var member := PartyRules.can_join_room(parties, PartyRules.PORT_START, "L0")
	if not bool(member["ok"]):
		failures.append("the leader of the reserved party can join that port")

	var claim_parties := {}
	var claim_inv := PartyRules.invite(claim_parties, "c1", "Cara", "uni", "white_mage", "c2", "Dan", "aethor", "assassin", 3)
	claim_parties = claim_inv["parties"]
	var claim_id := str((claim_inv["party"] as Dictionary)["id"])
	claim_parties = PartyRules.accept(claim_parties, "c2", claim_id, "Dan", "aethor", "assassin", 4)["parties"]
	var claimed := PartyRules.admission(claim_parties, 7780, "c1")
	if not bool(claimed["ok"]) or not bool(claimed["claim"]):
		failures.append("a leader joining a free port should claim it")
	if int((claimed["parties"][claim_id] as Dictionary).get("room_port", 0)) != 7780:
		failures.append("the claimed port is stored on the party")
	var wrong := PartyRules.admission(claimed["parties"], 7781, "c2")
	if bool(wrong["ok"]) or str(wrong["error"]) != "party_wrong_room":
		failures.append("a member joining a different port must be party_wrong_room")

	if not PartyRules.frames_visible(true, "em_jogo"):
		failures.append("tower frames stay visible during the tower run")
	if not PartyRules.frames_visible(false, "aguardando"):
		failures.append("castle frames are visible in peacetime")
	if PartyRules.frames_visible(false, "em_jogo") or PartyRules.frames_visible(false, "encerrada"):
		failures.append("war frames hide while the nations are fighting")

	# Promote & Disband (including releasing reserved tower port)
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
		failures.append("new leader should disband the whole party and release its room")
	if PartyRules.find_port_party_id(disband_ok["parties"], PartyRules.PORT_START) != "":
		failures.append("disband must release the reserved tower port")

	return {"pass": failures.is_empty(), "failures": failures}
