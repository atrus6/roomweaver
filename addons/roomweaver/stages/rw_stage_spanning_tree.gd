@tool
class_name RWStageSpanningTree
extends RWStage

## Minimum spanning tree over the candidates, plus some extra edges for
## loops (classic roguelike: a main line, dead-end branches, a few loops).


func stage_name() -> String:
	return "spanning_tree"


func run(ctx : RWContext) -> bool:
	var rng := ctx.rng(stage_name())
	var n := ctx.level.rooms.size()
	var uf := RWUnionFind.new(n)
	var rest : Array = []
	for e in ctx.candidate_edges:
		if uf.union(e.a, e.b):
			var k := RWContext.edge_key(e.a, e.b)
			ctx.tree_edges.append(k)
			ctx.edges.append(k)
		else:
			rest.append(e)

	var max_sockets := 0
	for t in ctx.templates:
		max_sockets = maxi(max_sockets, t.sockets.size())

	for e in rest:
		if rng.randf() >= ctx.profile.loop_chance:
			continue
		if ctx.degree(e.a) >= max_sockets or ctx.degree(e.b) >= max_sockets:
			continue
		var k := RWContext.edge_key(e.a, e.b)
		ctx.loop_edges.append(k)
		ctx.edges.append(k)

	if ctx.tree_edges.size() != n - 1:
		return ctx.fail(stage_name(), "spanning tree incomplete")
	return true
