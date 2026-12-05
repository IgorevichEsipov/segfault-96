class_name BugGen
extends RefCounted
## Procedural BugTrack tickets: the same shape as the hand-written ones in data/levels (code,
## bugs with fixes / hacks / decoy options, a step trace that ends in the failure, a fixed trace,
## hints, duck lines), built from a few classic bug families with randomized names and numbers.
## Deterministic for a given seed (Daily Standup gives everyone the same puzzle).

const THINGS := [["invoices", "INVOICES.DAT", "Invoice", "Linda (Accounting)"],
	["donuts", "DONUTS.DAT", "Donut", "Steve (Sales)"],
	["staplers", "STAPLERS.DAT", "Stapler", "Earl (Facilities)"],
	["pagers", "PAGERS.DAT", "Pager", "Gary (IT)"],
	["floppies", "FLOPPIES.DAT", "Floppy", "Gary (IT)"],
	["expenses", "EXPENSES.DAT", "Expense", "Linda (Accounting)"],
	["leads", "LEADS.DAT", "Sales lead", "Steve (Sales)"],
	["coffees", "COFFEE.LOG", "Coffee", "Priya (Intern)"],
	["overtime", "OVERTIME.DAT", "Overtime entry", "Frank (Legacy Systems)"],
	["printjobs", "SPOOL.DAT", "Print job", "Priya (Intern)"]]
const SUBJECTS := ["URGENT: %s report is wrong AGAIN", "%s total makes no sense", "why does the %s thing crash",
	"%s program is haunted (not a joke)", "re: re: re: FW: %s numbers", "Kowalski wants the %s report by 5"]
const SIGNOFFS := ["Please fix before Kowalski sees it.", "This is the third time this week.", "I didn't touch it. (I touched it.)",
	"Accounting is watching.", "No pressure. (Pressure.)", "Thanks in advance!! (I mean it this time.)"]
const FAMILIES := ["off_by_one", "overwrite", "int_div", "no_increment", "wrong_compare"]


static func generate(seed_v: int, tier := 1) -> Dictionary:
	var r := RandomNumberGenerator.new()
	r.seed = seed_v
	var th: Array = THINGS[r.randi() % THINGS.size()]
	var fam: String = FAMILIES[r.randi() % FAMILIES.size()]
	var n := r.randi_range(3, 4 + mini(tier, 3))
	var vals: Array = []
	for i in n:
		vals.append(r.randi_range(2, 40) * (5 if r.randf() < 0.5 else 1))
	var t: Dictionary
	match fam:
		"off_by_one":
			t = _off_by_one(th, vals)
		"overwrite":
			t = _overwrite(th, vals)
		"int_div":
			t = _int_div(th, vals)
		"no_increment":
			t = _no_increment(th, vals)
		_:
			t = _wrong_compare(th, vals)
	var sender: String = th[3]
	t.ticket = {"from": sender, "subject": SUBJECTS[r.randi() % SUBJECTS.size()] % str(th[2]).to_lower(),
		"body": "%s\n\n%s\n\n- %s" % [t.complaint, SIGNOFFS[r.randi() % SIGNOFFS.size()], sender.split(" ")[0]]}
	t.erase("complaint")
	t.generated = true
	t.family = fam
	return t


static func _arr(vals: Array) -> String:
	return "[" + ",".join(vals.map(func(v): return str(v))) + "]"


static func _sum(vals: Array) -> int:
	var s := 0
	for v in vals:
		s += int(v)
	return s


# ---- families --------------------------------------------------------------------------
static func _off_by_one(th: Array, vals: Array) -> Dictionary:
	var a: String = th[0]
	var n := vals.size()
	var code := ["// %s.C - totals the %s" % [a.to_upper(), a],
		"%s = load(\"%s\");  // %d %s: [0]..[%d]" % [a, th[1], n, a, n - 1],
		"total = 0;",
		"for (i = 0; i <= %d; i++) {" % n,
		"    total = total + %s[i];" % a,
		"}",
		"print(\"Total %s: \", total);" % a]
	var tr := [[2, {a: _arr(vals)}, ""], [3, {"total": "0"}, ""]]
	var fx := tr.duplicate(true)
	var s := 0
	for i in n:
		s += int(vals[i])
		for t in [tr, fx]:
			t.append([4, {"i": str(i)}, ""])
			t.append([5, {"total": str(s)}, ""])
	tr.append([4, {"i": str(n)}, ""])
	tr.append([5, {}, "", "ACCESS VIOLATION: %s[%d] is past the end (size %d)" % [a, n, n]])
	fx.append([4, {"i": str(n)}, ""])
	fx.append([7, {}, "Total %s: %d" % [a, s]])
	return {"file": a.to_upper() + ".C", "code": code, "trace": tr, "fixed_trace": fx, "duck": [4],
		"complaint": "The %s total crashes right after the last one. Every. Single. Time." % th[2].to_lower(),
		"bugs": [{"id": "main", "line": 4, "main": true, "title": "Loop runs one step too far",
			"fixes": ["for (i = 0; i < %d; i++) {" % n, "for (i = 0; i <= %d; i++) {" % (n - 1)],
			"hacks": ["for (i = 0; i <= %d; i++) { if (i == %d) break;  // HACK" % [n, n]],
			"options": ["for (i = 1; i <= %d; i++) {" % n, "for (i = 0; i < %d; i++) {" % n,
				"for (i = 0; i <= %d; i++) {" % (n + 1), "for (i = 0; i <= %d; i++) { if (i == %d) break;  // HACK" % [n, n]]}],
		"hints": ["It crashes right after the LAST %s. Watch i." % th[2].to_lower(),
			"%d items live in %s[0] to %s[%d]. What's the biggest i the loop allows?" % [n, a, a, n - 1],
			"Use < instead of <= on line 4."]}


static func _overwrite(th: Array, vals: Array) -> Dictionary:
	var a: String = th[0]
	var n := vals.size()
	var code := ["// %s.C - adds up the %s" % [a.to_upper(), a],
		"%s = load(\"%s\");" % [a, th[1]],
		"total = 0;",
		"for (i = 0; i < %d; i++) {" % n,
		"    total = %s[i];" % a,
		"}",
		"print(\"Total %s: \", total);" % a]
	var tr := [[2, {a: _arr(vals)}, ""], [3, {"total": "0"}, ""]]
	var fx := tr.duplicate(true)
	var s := 0
	for i in n:
		s += int(vals[i])
		tr.append([4, {"i": str(i)}, ""])
		tr.append([5, {"total": str(vals[i])}, ""])
		fx.append([4, {"i": str(i)}, ""])
		fx.append([5, {"total": str(s)}, ""])
	tr.append([7, {}, "Total %s: %d" % [a, int(vals[n - 1])], "TEST FAILED: expected %d. The total is just the last one." % s])
	fx.append([7, {}, "Total %s: %d" % [a, s]])
	return {"file": a.to_upper() + ".C", "code": code, "trace": tr, "fixed_trace": fx, "duck": [5],
		"complaint": "The %s total is always just the LAST %s. Where did the rest go?" % [a, th[2].to_lower()],
		"bugs": [{"id": "main", "line": 5, "main": true, "title": "Total is overwritten instead of added to",
			"fixes": ["    total = total + %s[i];" % a, "    total += %s[i];" % a],
			"hacks": ["    total = %d;  // HACK" % s],
			"options": ["    total = %s[i] + 1;" % a, "    total = total + %s[i];" % a, "    total = %d;  // HACK" % s,
				"    %s[i] = total;" % a]}],
		"hints": ["Watch total change as the loop runs. Does it ever grow?", "Line 5 REPLACES total every time.",
			"Add to it instead: total = total + %s[i];" % a]}


static func _int_div(th: Array, vals: Array) -> Dictionary:
	var a: String = th[0]
	var n := 2
	var v := [int(vals[0]) | 1, int(vals[1]) | 1]
	var s: int = int(v[0]) + int(v[1])
	if s % 2 == 0:
		v[1] += 1
		s += 1
	var code := ["// %s.C - average of two %s" % [a.to_upper(), a],
		"first = %d;" % v[0], "second = %d;" % v[1],
		"average = (first + second) / 2;",
		"print(\"Average %s: \", average);" % th[2].to_lower()]
	var exact := "%.1f" % (s / 2.0)
	var tr := [[2, {"first": str(v[0])}, ""], [3, {"second": str(v[1])}, ""], [4, {"average": str(s / 2)}, ""],
		[5, {}, "Average %s: %d" % [th[2].to_lower(), s / 2], "TEST FAILED: expected %s. Half of it fell off." % exact]]
	var fx := [[2, {"first": str(v[0])}, ""], [3, {"second": str(v[1])}, ""], [4, {"average": exact}, ""],
		[5, {}, "Average %s: %s" % [th[2].to_lower(), exact]]]
	return {"file": a.to_upper() + ".C", "code": code, "trace": tr, "fixed_trace": fx, "duck": [4],
		"complaint": "The average is always a whole number. %d and %d do NOT average to %d." % [v[0], v[1], s / 2],
		"bugs": [{"id": "main", "line": 4, "main": true, "title": "Integer division drops the fraction",
			"fixes": ["average = (first + second) / 2.0;"], "hacks": ["average = %s;  // HACK" % exact],
			"options": ["average = first + second / 2;", "average = (first + second) / 2.0;", "average = %s;  // HACK" % exact,
				"average = (first + second) * 2;"]}],
		"hints": ["What should the average of %d and %d be?" % v, "Dividing two whole numbers throws the remainder away.",
			"Divide by 2.0 so the result keeps its fraction."]}


static func _no_increment(th: Array, vals: Array) -> Dictionary:
	var a: String = th[0]
	var n := vals.size()
	var code := ["// %s.C - counts the %s" % [a.to_upper(), a],
		"%s = load(\"%s\");" % [a, th[1]],
		"i = 0;",
		"while (i < %d) {" % n,
		"    print(\"%s \", i + 1, \": \", %s[i]);" % [th[2], a],
		"    // (and then what?)",
		"}",
		"print(\"Done.\");"]
	var tr := [[2, {a: _arr(vals)}, ""], [3, {"i": "0"}, ""]]
	for k in 3:
		tr.append([4, {"i": "0"}, ""])
		tr.append([5, {}, "%s 1: %d" % [th[2], int(vals[0])]])
	tr[-1].append("HUNG: i never changes, so the loop never ends.")
	var fx := [[2, {a: _arr(vals)}, ""], [3, {"i": "0"}, ""]]
	for i in n:
		fx.append([4, {"i": str(i)}, ""])
		fx.append([5, {}, "%s %d: %d" % [th[2], i + 1, int(vals[i])]])
		fx.append([6, {"i": str(i + 1)}, ""])
	fx.append([4, {"i": str(n)}, ""])
	fx.append([8, {}, "Done."])
	return {"file": a.to_upper() + ".C", "code": code, "trace": tr, "fixed_trace": fx, "duck": [6],
		"complaint": "It prints the first %s over and over and never stops. The printer is crying." % th[2].to_lower(),
		"bugs": [{"id": "main", "line": 6, "main": true, "title": "The loop counter never moves",
			"fixes": ["    i = i + 1;", "    i++;", "    i += 1;"], "hacks": ["    break;  // HACK"],
			"options": ["    i = 0;", "    i = i + 1;", "    break;  // HACK", "    i = i - 1;"]}],
		"hints": ["Watch i. Does it ever change?", "Nothing inside the loop moves i forward.", "On line 6: i = i + 1;"]}


static func _wrong_compare(th: Array, vals: Array) -> Dictionary:
	var a: String = th[0]
	var n := vals.size()
	var code := ["// %s.C - finds the biggest of the %s" % [a.to_upper(), a],
		"%s = load(\"%s\");" % [a, th[1]],
		"best = %s[0];" % a,
		"for (i = 1; i < %d; i++) {" % n,
		"    if (%s[i] < best) best = %s[i];" % [a, a],
		"}",
		"print(\"Biggest %s: \", best);" % th[2].to_lower()]
	var tr := [[2, {a: _arr(vals)}, ""], [3, {"best": str(vals[0])}, ""]]
	var fx := tr.duplicate(true)
	var lo := int(vals[0])
	var hi := int(vals[0])
	for i in range(1, n):
		lo = mini(lo, int(vals[i]))
		hi = maxi(hi, int(vals[i]))
		tr.append([4, {"i": str(i)}, ""])
		tr.append([5, {"best": str(lo)}, ""])
		fx.append([4, {"i": str(i)}, ""])
		fx.append([5, {"best": str(hi)}, ""])
	if lo == hi:
		lo = hi - 1
	tr.append([7, {}, "Biggest %s: %d" % [th[2].to_lower(), lo], "TEST FAILED: expected %d. That's the SMALLEST one." % hi])
	fx.append([7, {}, "Biggest %s: %d" % [th[2].to_lower(), hi]])
	return {"file": a.to_upper() + ".C", "code": code, "trace": tr, "fixed_trace": fx, "duck": [5],
		"complaint": "The 'biggest %s' report keeps showing the smallest one. Kowalski thinks we're broke." % th[2].to_lower(),
		"bugs": [{"id": "main", "line": 5, "main": true, "title": "Comparison is backwards",
			"fixes": ["    if (%s[i] > best) best = %s[i];" % [a, a], "    if (best < %s[i]) best = %s[i];" % [a, a]],
			"hacks": ["    best = %d;  // HACK" % hi],
			"options": ["    if (%s[i] > best) best = %s[i];" % [a, a], "    if (%s[i] == best) best = %s[i];" % [a, a],
				"    best = %d;  // HACK" % hi, "    if (%s[i] < best) best = 0;" % a]}],
		"hints": ["Is 'best' getting bigger or smaller as the loop runs?", "The comparison on line 5 keeps the SMALLER value.",
			"Flip it: if (%s[i] > best) best = %s[i];" % [a, a]]}
