extends RefCounted
## Unit tests for MobData, locked to the milestone-3 mobs + battle-feel
## addendum: three warrior mobs named Boneco, faction mob, posted in a
## staggered neutral camp on the west side away from all nation spawns and
## the relic, with sight, leash, wander, speed, and wind-up constants.


static func run() -> Dictionary:
	var failures: Array[String] = []

	# Identity.
	if MobData.FACTION != "mob":
		failures.append("faction is not mob")
	if MobData.NAME != "Boneco":
		failures.append("name is not Boneco")
	if MobData.CLASS != "warrior":
		failures.append("class is not the reused warrior")
	if MobData.CLASS != "paladin" and not SkillData.valid_class(MobData.CLASS):
		failures.append("mob class is not a real class code")

	# Warrior stats reused as-is: no new numbers for the mobs.
	if ClassData.max_hp(MobData.CLASS) != 130 or ClassData.max_mp(MobData.CLASS) != 50:
		failures.append("the mob does not reuse the warrior 130/50 stats")

	# Combat and AI constants.
	if MobData.AGGRO_RANGE != SkillData.ATTACK_RANGE:
		failures.append("aggro melee reach is not the Golpe reach")
	if not is_equal_approx(MobData.SIGHT_RANGE, 10.0):
		failures.append("sight range is not 10 m")
	if not is_equal_approx(MobData.LEASH_RANGE, 20.0):
		failures.append("leash range is not 20 m")
	if not is_equal_approx(MobData.WANDER_RADIUS, 4.0):
		failures.append("wander radius is not 4 m")
	if not is_equal_approx(MobData.CHASE_SPEED, 0.9):
		failures.append("chase speed is not 0.9x")
	if not is_equal_approx(MobData.WINDUP_TIME, 0.6):
		failures.append("wind-up time is not 0.6 s")
	if MobData.STRIKE_DAMAGE != 2:
		failures.append("training strike damage is not 2")
	if not is_equal_approx(MobData.STRIKE_COOLDOWN, 8.0):
		failures.append("training strike cooldown is not 8 s")

	# Three posts in the neutral west camp: outside the relic radius (even at
	# full leash), clear of the central crossing, and far from every spawn.
	if MobData.POSTS.size() != 3:
		failures.append("there are not three posts")
	var expected := [
		Vector3(-36.0, 1.5, -12.0),
		Vector3(-29.0, 1.5, 0.0),
		Vector3(-38.0, 1.5, 12.0),
	]
	for index in expected.size():
		if MobData.POSTS[index] != expected[index]:
			failures.append("post %d is not %s" % [index, str(expected[index])])
	for post in MobData.POSTS:
		if Vector2(post.x, post.z).length() <= RelicRules.RELIC_RADIUS + MobData.LEASH_RANGE:
			failures.append("a post can leash into the relic radius")
		if absf(post.x) < 4.0 and absf(post.z) < 10.0:
			failures.append("a post blocks the central crossing")
		for spawn in [Vector3(0.0, 1.5, 38.0), Vector3(0.0, 1.5, -38.0), Vector3(38.0, 1.5, 0.0)]:
			var flat := Vector2(post.x - spawn.x, post.z - spawn.z).length()
			if flat <= MobData.SIGHT_RANGE + MobData.WANDER_RADIUS:
				failures.append("a post sits inside sight of a nation spawn")

	# Ids: sequential, far from the ENet peer range, never in the roster.
	if MobData.MOB_ID_BASE < 2000000000:
		failures.append("the id base is too close to the peer id range")
	for index in 3:
		if MobData.mob_id(index) != MobData.MOB_ID_BASE + index:
			failures.append("mob ids are not sequential from the base")

	return {"pass": failures.is_empty(), "failures": failures}
