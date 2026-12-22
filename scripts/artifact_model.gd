class_name ArtifactModel
extends RefCounted
## Small low-poly models for the fifty finds, by kind. Origin at the bottom centre.


static func make(kind: String) -> Node3D:
	var n := Node3D.new()
	var paper := Color(0.86, 0.82, 0.72)
	match kind:
		"ticket", "card", "stamp":
			Gfx.box(n, Vector3(0.12, 0.004, 0.07), Vector3(0, 0.003, 0), paper if kind != "card" else Color(0.7, 0.75, 0.8))
			Gfx.box(n, Vector3(0.08, 0.005, 0.01), Vector3(0, 0.006, 0.01), Color(0.3, 0.2, 0.2))
		"paper", "letter", "map":
			Gfx.box(n, Vector3(0.21, 0.004, 0.28), Vector3(0, 0.003, 0), paper)
			for i in 5:
				Gfx.box(n, Vector3(0.15, 0.005, 0.006), Vector3(0, 0.006, -0.09 + i * 0.04), Color(0.35, 0.3, 0.28))
			if kind == "letter":
				Gfx.box(n, Vector3(0.04, 0.006, 0.05), Vector3(0.07, 0.007, -0.1), Color(0.6, 0.2, 0.15))
		"coin", "badge":
			Gfx.cyl(n, 0.03, 0.03, 0.006, Vector3(0, 0.004, 0), Color(0.7, 0.6, 0.35) if kind == "coin" else Color(0.7, 0.2, 0.15), 8)
		"chalk", "crayon", "candle":
			var c: Color = {"chalk": Color(0.9, 0.9, 0.88), "crayon": Color(0.2, 0.35, 0.75), "candle": Color(0.9, 0.82, 0.55)}[kind]
			var m := Gfx.cyl(n, 0.012, 0.012, 0.1, Vector3(0, 0.012, 0), c, 6)
			m.rotation.z = PI / 2
		"toy":
			Gfx.box(n, Vector3(0.04, 0.08, 0.03), Vector3(0, 0.04, 0), Color(0.5, 0.5, 0.52))
			Gfx.ball(n, 0.022, Vector3(0, 0.1, 0), Color(0.55, 0.55, 0.57), 6)
		"tape":
			Gfx.box(n, Vector3(0.1, 0.016, 0.065), Vector3(0, 0.008, 0), Color(0.12, 0.12, 0.12))
			Gfx.box(n, Vector3(0.08, 0.017, 0.03), Vector3(0, 0.009, -0.008), Color(0.85, 0.8, 0.7))
		"glove", "scarf", "ribbon":
			var c2: Color = {"glove": Color(0.6, 0.25, 0.25), "scarf": Color(0.5, 0.45, 0.35), "ribbon": Color(0.3, 0.4, 0.7)}[kind]
			Gfx.box(n, Vector3(0.12 if kind == "glove" else 0.4, 0.02, 0.09 if kind == "glove" else 0.08), Vector3(0, 0.01, 0), c2)
		"lighter", "flashlight", "thermometer", "whistle", "drumstick", "hook":
			var sz: Vector3 = {"lighter": Vector3(0.03, 0.05, 0.012), "flashlight": Vector3(0.15, 0.03, 0.03), "thermometer": Vector3(0.12, 0.008, 0.008),
				"whistle": Vector3(0.05, 0.02, 0.02), "drumstick": Vector3(0.38, 0.016, 0.016), "hook": Vector3(0.04, 0.004, 0.004)}[kind]
			var c3: Color = {"lighter": Color(0.7, 0.68, 0.6), "flashlight": Color(0.2, 0.2, 0.22), "thermometer": Color(0.85, 0.9, 0.9),
				"whistle": Color(0.65, 0.65, 0.6), "drumstick": Color(0.7, 0.58, 0.4), "hook": Color(0.7, 0.7, 0.7)}[kind]
			Gfx.box(n, sz, Vector3(0, sz.y / 2.0, 0), c3)
		"brick":
			Gfx.box(n, Vector3(0.25, 0.065, 0.12), Vector3(0, 0.033, 0), Color(0.5, 0.28, 0.2))
		"weight", "stone":
			Gfx.cyl(n, 0.025 if kind == "weight" else 0.04, 0.03 if kind == "weight" else 0.045, 0.04, Vector3(0, 0.02, 0), Color(0.3, 0.3, 0.3) if kind == "weight" else Color(0.55, 0.55, 0.52), 6)
		"key":
			Gfx.box(n, Vector3(0.12, 0.01, 0.02), Vector3(0, 0.005, 0), Color(0.4, 0.35, 0.3))
			Gfx.box(n, Vector3(0.04, 0.01, 0.04), Vector3(-0.07, 0.005, 0), Color(0.4, 0.35, 0.3))
		"flower":
			Gfx.box(n, Vector3(0.006, 0.18, 0.006), Vector3(0, 0.09, 0), Color(0.35, 0.4, 0.3))
			Gfx.ball(n, 0.03, Vector3(0, 0.19, 0), Color(0.75, 0.7, 0.75), 6)
		"locket":
			Gfx.cyl(n, 0.025, 0.025, 0.008, Vector3(0, 0.004, 0), Color(0.75, 0.65, 0.4), 8)
			Gfx.box(n, Vector3(0.1, 0.003, 0.003), Vector3(0.06, 0.002, 0), Color(0.75, 0.65, 0.4))
		"bottle":
			Gfx.cyl(n, 0.03, 0.035, 0.2, Vector3(0, 0.035, 0), Color(0.4, 0.55, 0.45), 6).rotation.z = PI / 2
		"pick":
			Gfx.cyl(n, 0.02, 0.02, 0.003, Vector3(0, 0.002, 0), Color(0.6, 0.2, 0.2), 3)
		"button":
			Gfx.cyl(n, 0.012, 0.012, 0.006, Vector3(0, 0.003, 0), Color(0.1, 0.08, 0.06), 6)
		"photo":
			Gfx.box(n, Vector3(0.1, 0.004, 0.075), Vector3(0, 0.002, 0), Color(0.9, 0.88, 0.82))
			Gfx.box(n, Vector3(0.085, 0.005, 0.055), Vector3(0, 0.004, 0.003), Color(0.45, 0.5, 0.55))
		"film":
			Gfx.box(n, Vector3(0.2, 0.003, 0.035), Vector3(0, 0.002, 0), Color(0.15, 0.13, 0.1))
		"ball":
			Gfx.ball(n, 0.06, Vector3(0, 0.06, 0), Color(0.6, 0.2, 0.18), 8)
		_:
			Gfx.box(n, Vector3(0.08, 0.05, 0.08), Vector3(0, 0.025, 0), Color(0.6, 0.55, 0.45))
	return n
