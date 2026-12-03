extends RefCounted
## Unit tests for MobData, locked to the milestone-3 mobs addendum: three
## warrior dummies named Boneco, faction mob, posted in the open field away
## from the relic, with ids far from the peer range.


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

	# Warrior stats reused as-is: no new numbers for the dummies.
	if ClassData.max_hp(MobData.CLASS) != 130 or ClassData.max_mp(MobData.CLASS) != 50:
		failures.append("the dummy does not reuse the warrior 130/50 stats")

	# The aggro reach is the Golpe reach, not a new constant.
	if MobData.AGGRO_RANGE != SkillData.ATTACK_RANGE:
		failures.append("aggro range is not the Golpe reach")

	# Three posts, in the open field, outside the relic radius and clear
	# of the plinth line.
	if MobData.POSTS.size() != 3:
		failures.append("there are not three posts")
	var expected := [
		Vector3(-15.0, 1.5, -40.0),
		Vector3(0.0, 1.5, -44.0),
		Vector3(15.0, 1.5, -40.0),
	]
	for index in expected.size():
		if MobData.POSTS[index] != expected[index]:
			failures.append("post %d is not %s" % [index, str(expected[index])])
	for post in MobData.POSTS:
		if Vector2(post.x, post.z).length() <= RelicRules.RELIC_RADIUS:
			failures.append("a post sits inside the relic radius")
		if absf(post.x) < 4.0 and absf(post.z) < 10.0:
			failures.append("a post blocks the central crossing")

	# Ids: sequential, far from the ENet peer range, never in the roster.
	if MobData.MOB_ID_BASE < 2000000000:
		failures.append("the id base is too close to the peer id range")
	for index in 3:
		if MobData.mob_id(index) != MobData.MOB_ID_BASE + index:
			failures.append("mob ids are not sequential from the base")

	return {"pass": failures.is_empty(), "failures": failures}
