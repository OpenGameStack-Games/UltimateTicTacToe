class_name UltimateAI
extends RefCounted

## Pure-GDScript Single Player AI engine for classic Ultimate Tic-Tac-Toe.
## Supports four difficulty tiers ("easy", "medium", "hard", "expert") using
## probabilistic tactics, 1-ply heuristics, and iterative-deepening negamax
## alpha-beta search with move ordering, macro fork detection, Free-Move trap
## awareness, and explicit node/time budgets. Operates exclusively on internal
## flat state copied from UltimateBoard so caller boards are never mutated.

const DIFFICULTY_EASY: String = "easy"
const DIFFICULTY_MEDIUM: String = "medium"
const DIFFICULTY_HARD: String = "hard"
const DIFFICULTY_EXPERT: String = "expert"

const WIN_SCORE: int = 1000000
const INF_SCORE: int = 2000000
const IMMEDIATE_WIN_CUTOFF: int = 999000

const EASY_LOCAL_WIN_CHANCE: float = 0.60
const EASY_LOCAL_BLOCK_CHANCE: float = 0.50

const MEDIUM_MACRO_WIN_SCORE: int = 1000000
const MEDIUM_FATAL_REPLY_PENALTY: int = 500000
const MEDIUM_LOCAL_WIN_BASE: int = 1400
const MEDIUM_LOCAL_BLOCK_BASE: int = 700
const MEDIUM_LOCAL_TWO_BONUS: int = 180
const MEDIUM_MACRO_TWO_BONUS: int = 2200
const MEDIUM_MACRO_BLOCK_BONUS: int = 2600
const MEDIUM_FREE_MOVE_PENALTY: int = 950
const MEDIUM_FREE_MOVE_THREAT_EXTRA: int = 500
const MEDIUM_ROUTED_LOCAL_THREAT_PENALTY: int = 800

const DEFAULT_HARD_MAX_NODES: int = 3200
const DEFAULT_HARD_MAX_TIME_MS: int = 180
const DEFAULT_EXPERT_MAX_NODES: int = 3800
const DEFAULT_EXPERT_MAX_TIME_MS: int = 240

const HARD_FORCED_TARGET_DEPTH: int = 4
const HARD_LOW_BRANCH_TARGET_DEPTH: int = 5
const HARD_FREE_MOVE_TARGET_DEPTH: int = 3
const EXPERT_FORCED_TARGET_DEPTH: int = 6
const EXPERT_LOW_BRANCH_TARGET_DEPTH: int = 7
const EXPERT_FREE_MOVE_TARGET_DEPTH: int = 4

const LOW_BRANCH_THRESHOLD: int = 4
const WIDE_FREE_MOVE_THRESHOLD: int = 20
const MAX_SEARCH_PLY: int = 16
const TIME_CHECK_MASK: int = 63
const KILLER_SLOTS_PER_PLY: int = 2

## Strategic positional weights favoring center (4) > corners (0,2,6,8) > edges.
const POSITION_WEIGHTS: Array[int] = [
	3, 2, 3,
	2, 4, 2,
	3, 2, 3,
]

## Line indices (into UltimateBoard.WINNING_LINES) passing through each cell/sub-board index.
const LINES_THROUGH_INDEX: Array[Array] = [
	[0, 3, 6],
	[0, 4],
	[0, 5, 7],
	[1, 3],
	[1, 4, 6, 7],
	[1, 5],
	[2, 3, 7],
	[2, 4],
	[2, 5, 6],
]

## Configurable search budgets per tier (checked periodically during search).
var max_nodes_hard: int = DEFAULT_HARD_MAX_NODES
var max_time_ms_hard: int = DEFAULT_HARD_MAX_TIME_MS
var max_nodes_expert: int = DEFAULT_EXPERT_MAX_NODES
var max_time_ms_expert: int = DEFAULT_EXPERT_MAX_TIME_MS

# Internal reversible search state copied from caller board before each search.
var _cells: PackedInt32Array = PackedInt32Array()
var _sub_states: PackedInt32Array = PackedInt32Array()
var _sub_filled_counts: PackedInt32Array = PackedInt32Array()
var _open_sub_count: int = 9
var _active_target: int = UltimateBoard.FREE_MOVE

# Pre-allocated flat winning line indices (8 lines * 3 indices) for fast leaf evaluation.
const LINE_A: Array[int] = [0, 3, 6, 0, 1, 2, 0, 2]
const LINE_B: Array[int] = [1, 4, 7, 3, 4, 5, 4, 4]
const LINE_C: Array[int] = [2, 5, 8, 6, 7, 8, 8, 6]

# Per-search budget and move-ordering scratch state (reused to avoid per-node allocations).
var _nodes_visited: int = 0
var _node_budget: int = DEFAULT_HARD_MAX_NODES
var _deadline_ms: int = 0
var _search_aborted: bool = false
var _killer_moves: PackedInt32Array = PackedInt32Array()
var _x_local_scores: PackedInt32Array = PackedInt32Array()
var _o_local_scores: PackedInt32Array = PackedInt32Array()
var _ply_moves: Array[PackedInt32Array] = []
var _ply_order_scores: Array[PackedInt32Array] = []


func _init() -> void:
	_cells.resize(UltimateBoard.TOTAL_CELLS)
	_sub_states.resize(UltimateBoard.SUB_BOARD_COUNT)
	_sub_filled_counts.resize(UltimateBoard.SUB_BOARD_COUNT)
	_killer_moves.resize(MAX_SEARCH_PLY * KILLER_SLOTS_PER_PLY)
	_killer_moves.fill(UltimateBoard.UNSET_INDEX)
	_x_local_scores.resize(UltimateBoard.SUB_BOARD_COUNT)
	_o_local_scores.resize(UltimateBoard.SUB_BOARD_COUNT)
	_ply_moves.resize(MAX_SEARCH_PLY + 1)
	_ply_order_scores.resize(MAX_SEARCH_PLY + 1)
	for p: int in range(MAX_SEARCH_PLY + 1):
		var mv_buf: PackedInt32Array = PackedInt32Array()
		mv_buf.resize(UltimateBoard.TOTAL_CELLS)
		_ply_moves[p] = mv_buf
		var sc_buf: PackedInt32Array = PackedInt32Array()
		sc_buf.resize(UltimateBoard.TOTAL_CELLS)
		_ply_order_scores[p] = sc_buf


## Selects a legal move dictionary `{"sub_board": int, "cell": int}` for `ai_mark`.
## Returns `{"sub_board": -1, "cell": -1}` when `board` is null, finished, has no
## legal moves, or `ai_mark` is invalid. Never mutates the caller's `board`.
func choose_move(
	board: UltimateBoard,
	ai_mark: int,
	difficulty: String,
	rng: RandomNumberGenerator = null
) -> Dictionary:
	if board == null:
		push_warning("UltimateAI.choose_move: Board is null.")
		return _invalid_move()

	if board.is_match_over():
		return _invalid_move()

	if ai_mark != UltimateBoard.PLAYER_X and ai_mark != UltimateBoard.PLAYER_O:
		push_warning("UltimateAI.choose_move: Invalid ai_mark %d." % ai_mark)
		return _invalid_move()

	var legal_moves: Array[Vector2i] = board.get_legal_moves()
	if legal_moves.is_empty():
		return _invalid_move()

	if legal_moves.size() == 1:
		return {"sub_board": legal_moves[0].x, "cell": legal_moves[0].y}

	if board.current_player != ai_mark:
		push_warning(
			"UltimateAI.choose_move: board.current_player (%d) differs from ai_mark (%d); evaluating for ai_mark."
			% [board.current_player, ai_mark]
		)

	var active_rng: RandomNumberGenerator = rng
	if active_rng == null:
		active_rng = RandomNumberGenerator.new()
		active_rng.randomize()

	var normalized: String = _normalize_difficulty(difficulty)
	_nodes_visited = 0
	_search_aborted = false
	_load_board_state(board)

	var chosen: Vector2i = legal_moves[0]
	match normalized:
		DIFFICULTY_EASY:
			chosen = _choose_easy_move(legal_moves, ai_mark, active_rng)
		DIFFICULTY_MEDIUM:
			chosen = _choose_medium_move(legal_moves, ai_mark, active_rng)
		DIFFICULTY_HARD:
			chosen = _choose_search_move(legal_moves, ai_mark, false, active_rng)
		DIFFICULTY_EXPERT:
			chosen = _choose_search_move(legal_moves, ai_mark, true, active_rng)

	return {"sub_board": chosen.x, "cell": chosen.y}


func _invalid_move() -> Dictionary:
	return {"sub_board": UltimateBoard.UNSET_INDEX, "cell": UltimateBoard.UNSET_INDEX}


func _normalize_difficulty(difficulty: String) -> String:
	var norm: String = difficulty.strip_edges().to_lower()
	if norm == DIFFICULTY_EASY or norm == DIFFICULTY_MEDIUM or norm == DIFFICULTY_HARD or norm == DIFFICULTY_EXPERT:
		return norm
	push_warning("UltimateAI.choose_move: Unknown difficulty '%s'; falling back to 'medium'." % difficulty)
	return DIFFICULTY_MEDIUM


func _load_board_state(board: UltimateBoard) -> void:
	for i: int in range(UltimateBoard.TOTAL_CELLS):
		_cells[i] = board.cells[i]

	_open_sub_count = 0
	for sb: int in range(UltimateBoard.SUB_BOARD_COUNT):
		var st: int = board.sub_board_states[sb]
		_sub_states[sb] = st
		if st == UltimateBoard.OPEN:
			_open_sub_count += 1
		var base: int = sb * UltimateBoard.CELLS_PER_SUB_BOARD
		var filled: int = 0
		for c: int in range(UltimateBoard.CELLS_PER_SUB_BOARD):
			if _cells[base + c] != UltimateBoard.EMPTY:
				filled += 1
		_sub_filled_counts[sb] = filled

	_active_target = board.active_target_board


func _choose_easy_move(
	legal_moves: Array[Vector2i],
	ai_mark: int,
	rng: RandomNumberGenerator
) -> Vector2i:
	var opp_mark: int = UltimateBoard.opponent_of(ai_mark)
	var local_wins: Array[Vector2i] = []
	var local_blocks: Array[Vector2i] = []

	for mv: Vector2i in legal_moves:
		if _move_wins_sub_board(mv.x, mv.y, ai_mark):
			local_wins.append(mv)
		elif _move_wins_sub_board(mv.x, mv.y, opp_mark):
			local_blocks.append(mv)

	if not local_wins.is_empty() and rng.randf() < EASY_LOCAL_WIN_CHANCE:
		return local_wins[rng.randi_range(0, local_wins.size() - 1)]

	if not local_blocks.is_empty() and rng.randf() < EASY_LOCAL_BLOCK_CHANCE:
		return local_blocks[rng.randi_range(0, local_blocks.size() - 1)]

	return legal_moves[rng.randi_range(0, legal_moves.size() - 1)]


func _choose_medium_move(
	legal_moves: Array[Vector2i],
	ai_mark: int,
	rng: RandomNumberGenerator
) -> Vector2i:
	var opp_mark: int = UltimateBoard.opponent_of(ai_mark)
	var best_score: int = -INF_SCORE
	var best_moves: Array[Vector2i] = []

	for mv: Vector2i in legal_moves:
		var score: int = _score_medium_move(mv.x, mv.y, ai_mark, opp_mark)
		if score > best_score:
			best_score = score
			best_moves.clear()
			best_moves.append(mv)
		elif score == best_score:
			best_moves.append(mv)

	return best_moves[rng.randi_range(0, best_moves.size() - 1)]


func _score_medium_move(sb: int, cell: int, ai_mark: int, opp_mark: int) -> int:
	var wins_sub: bool = _move_wins_sub_board(sb, cell, ai_mark)
	var blocks_sub: bool = _move_wins_sub_board(sb, cell, opp_mark)
	var creates_local_two: int = _count_local_twos_created(sb, cell, ai_mark)
	var creates_macro_two: bool = wins_sub and _sub_win_creates_macro_two(sb, ai_mark)
	var blocks_macro_two_setup: bool = blocks_sub and _sub_win_creates_macro_two(sb, opp_mark)
	var blocks_macro_line: bool = wins_sub and _sub_win_blocks_opponent_macro_two(sb, opp_mark)

	var prev_target: int = _active_target
	var prev_sub_state: int = _sub_states[sb]
	var prev_open_subs: int = _open_sub_count
	var prev_filled: int = _sub_filled_counts[sb]

	var outcome: int = _make_internal_move(sb, cell, ai_mark)
	var score: int = 0

	if outcome == 1:
		score = MEDIUM_MACRO_WIN_SCORE
	elif outcome == 2:
		score = 0
	else:
		if _has_immediate_macro_win(opp_mark):
			score -= MEDIUM_FATAL_REPLY_PENALTY

		if wins_sub:
			score += MEDIUM_LOCAL_WIN_BASE + POSITION_WEIGHTS[sb] * 80
			if creates_macro_two:
				score += MEDIUM_MACRO_TWO_BONUS
			if blocks_macro_line:
				score += MEDIUM_MACRO_BLOCK_BONUS

		if blocks_sub:
			score += MEDIUM_LOCAL_BLOCK_BASE
			if blocks_macro_two_setup:
				score += MEDIUM_MACRO_BLOCK_BONUS

		score += creates_local_two * MEDIUM_LOCAL_TWO_BONUS
		score += POSITION_WEIGHTS[cell] * 14 + POSITION_WEIGHTS[sb] * 10

		if _active_target == UltimateBoard.FREE_MOVE:
			score -= MEDIUM_FREE_MOVE_PENALTY
			if _player_has_any_local_win(opp_mark):
				score -= MEDIUM_FREE_MOVE_THREAT_EXTRA
		else:
			if _has_immediate_local_win(_active_target, opp_mark):
				score -= MEDIUM_ROUTED_LOCAL_THREAT_PENALTY
			else:
				score -= _count_local_twos_in_board(_active_target, opp_mark) * 140
				score += _count_local_twos_in_board(_active_target, ai_mark) * 60

	_unmake_internal_move(sb, cell, prev_target, prev_sub_state, prev_open_subs, prev_filled)
	return score


func _choose_search_move(
	legal_moves: Array[Vector2i],
	ai_mark: int,
	is_expert: bool,
	rng: RandomNumberGenerator
) -> Vector2i:
	var opp_mark: int = UltimateBoard.opponent_of(ai_mark)
	var move_count: int = legal_moves.size()
	var root_moves: PackedInt32Array = PackedInt32Array()
	var root_order_scores: PackedInt32Array = PackedInt32Array()
	root_moves.resize(move_count)
	root_order_scores.resize(move_count)

	# Return immediately if a 1-ply forced macro win exists at the root.
	var immediate_wins: Array[Vector2i] = []
	for i: int in range(move_count):
		var mv: Vector2i = legal_moves[i]
		if _move_wins_sub_board(mv.x, mv.y, ai_mark) and _sub_win_completes_macro(mv.x, ai_mark):
			immediate_wins.append(mv)
	if not immediate_wins.is_empty():
		return immediate_wins[rng.randi_range(0, immediate_wins.size() - 1)]

	# Prepare initial heuristic move ordering before iterative deepening.
	for i: int in range(move_count):
		var mv: Vector2i = legal_moves[i]
		var encoded: int = mv.x * UltimateBoard.CELLS_PER_SUB_BOARD + mv.y
		root_moves[i] = encoded
		root_order_scores[i] = _score_move_for_ordering(mv.x, mv.y, ai_mark, opp_mark, is_expert, UltimateBoard.UNSET_INDEX, 0)
	_insertion_sort_moves(root_moves, root_order_scores, move_count)

	var max_nodes: int = max_nodes_expert if is_expert else max_nodes_hard
	var max_time_ms: int = max_time_ms_expert if is_expert else max_time_ms_hard
	var target_depth: int = _compute_target_depth(move_count, is_expert)

	_nodes_visited = 0
	_node_budget = max_nodes
	_deadline_ms = Time.get_ticks_msec() + max_time_ms
	_search_aborted = false
	_killer_moves.fill(UltimateBoard.UNSET_INDEX)

	var initial_best_encoded: int = root_moves[0]
	var completed_best_encoded: int = initial_best_encoded
	var depth_scores: PackedInt32Array = PackedInt32Array()
	depth_scores.resize(move_count)

	for depth: int in range(1, target_depth + 1):
		var best_score_this_depth: int = -INF_SCORE
		var best_moves_this_depth: Array[int] = []
		var alpha: int = -INF_SCORE
		var beta: int = INF_SCORE
		var completed_full_depth: bool = true

		# Promote the previous completed iteration's best move to the front.
		if depth > 1:
			_promote_move(root_moves, move_count, completed_best_encoded)

		for i: int in range(move_count):
			if _check_budget_exceeded():
				completed_full_depth = false
				break

			var encoded: int = root_moves[i]
			var sb: int = encoded / UltimateBoard.CELLS_PER_SUB_BOARD
			var cell: int = encoded % UltimateBoard.CELLS_PER_SUB_BOARD

			var prev_target: int = _active_target
			var prev_sub_state: int = _sub_states[sb]
			var prev_open_subs: int = _open_sub_count
			var prev_filled: int = _sub_filled_counts[sb]

			var outcome: int = _make_internal_move(sb, cell, ai_mark)
			var score: int = 0
			if outcome == 1:
				score = WIN_SCORE - 1
			elif outcome == 2:
				score = 0
			else:
				score = -_negamax(opp_mark, depth - 1, -beta, -alpha, 1, is_expert)

			_unmake_internal_move(sb, cell, prev_target, prev_sub_state, prev_open_subs, prev_filled)

			if _search_aborted:
				completed_full_depth = false
				break

			depth_scores[i] = score
			if score > best_score_this_depth:
				best_score_this_depth = score
				best_moves_this_depth.clear()
				best_moves_this_depth.append(encoded)
			elif score == best_score_this_depth:
				best_moves_this_depth.append(encoded)

			# Keep full alpha window across exact best ties so rng can break ties consistently.
			if score > alpha:
				alpha = score - 1 if score > -INF_SCORE + 1 else -INF_SCORE

		if not completed_full_depth or best_moves_this_depth.is_empty():
			break

		completed_best_encoded = best_moves_this_depth[rng.randi_range(0, best_moves_this_depth.size() - 1)]

		# Reorder root moves by completed depth score for the next iteration.
		for i: int in range(move_count):
			root_order_scores[i] = depth_scores[i]
		_insertion_sort_moves(root_moves, root_order_scores, move_count)

		if best_score_this_depth >= IMMEDIATE_WIN_CUTOFF or best_score_this_depth <= -IMMEDIATE_WIN_CUTOFF:
			break

	return Vector2i(
		completed_best_encoded / UltimateBoard.CELLS_PER_SUB_BOARD,
		completed_best_encoded % UltimateBoard.CELLS_PER_SUB_BOARD
	)


func _compute_target_depth(move_count: int, is_expert: bool) -> int:
	if is_expert:
		if move_count <= LOW_BRANCH_THRESHOLD:
			return EXPERT_LOW_BRANCH_TARGET_DEPTH
		if move_count > WIDE_FREE_MOVE_THRESHOLD:
			return EXPERT_FREE_MOVE_TARGET_DEPTH
		return EXPERT_FORCED_TARGET_DEPTH
	else:
		if move_count <= LOW_BRANCH_THRESHOLD:
			return HARD_LOW_BRANCH_TARGET_DEPTH
		if move_count > WIDE_FREE_MOVE_THRESHOLD:
			return HARD_FREE_MOVE_TARGET_DEPTH
		return HARD_FORCED_TARGET_DEPTH


func _negamax(
	player: int,
	depth: int,
	alpha: int,
	beta: int,
	ply: int,
	is_expert: bool
) -> int:
	if _check_budget_exceeded():
		return 0

	if depth <= 0 or ply >= MAX_SEARCH_PLY:
		return _evaluate_position(player, ply, is_expert)

	var moves: PackedInt32Array = _ply_moves[ply]
	var order_scores: PackedInt32Array = _ply_order_scores[ply]
	var move_count: int = _generate_internal_moves(moves)
	if move_count == 0:
		return 0

	var opp: int = UltimateBoard.opponent_of(player)
	for i: int in range(move_count):
		var encoded: int = moves[i]
		var sb: int = encoded / UltimateBoard.CELLS_PER_SUB_BOARD
		var cell: int = encoded % UltimateBoard.CELLS_PER_SUB_BOARD
		if _move_wins_sub_board(sb, cell, player) and _sub_win_completes_macro(sb, player):
			return WIN_SCORE - (ply + 1)
		order_scores[i] = _score_move_for_ordering(sb, cell, player, opp, is_expert, UltimateBoard.UNSET_INDEX, ply)

	_insertion_sort_moves(moves, order_scores, move_count)

	var best_score: int = -INF_SCORE
	var cur_alpha: int = alpha

	for i: int in range(move_count):
		var encoded: int = moves[i]
		var sb: int = encoded / UltimateBoard.CELLS_PER_SUB_BOARD
		var cell: int = encoded % UltimateBoard.CELLS_PER_SUB_BOARD

		var prev_target: int = _active_target
		var prev_sub_state: int = _sub_states[sb]
		var prev_open_subs: int = _open_sub_count
		var prev_filled: int = _sub_filled_counts[sb]

		var outcome: int = _make_internal_move(sb, cell, player)
		var score: int = 0
		if outcome == 1:
			score = WIN_SCORE - (ply + 1)
		elif outcome == 2:
			score = 0
		else:
			score = -_negamax(opp, depth - 1, -beta, -cur_alpha, ply + 1, is_expert)

		_unmake_internal_move(sb, cell, prev_target, prev_sub_state, prev_open_subs, prev_filled)

		if _search_aborted:
			return 0

		if score > best_score:
			best_score = score
		if score > cur_alpha:
			cur_alpha = score
		if cur_alpha >= beta:
			_record_killer_move(ply, encoded)
			break

	return best_score


func _check_budget_exceeded() -> bool:
	if _search_aborted:
		return true
	_nodes_visited += 1
	if _nodes_visited >= _node_budget:
		_search_aborted = true
		return true
	if (_nodes_visited & TIME_CHECK_MASK) == 0:
		if Time.get_ticks_msec() >= _deadline_ms:
			_search_aborted = true
			return true
	return false


func _record_killer_move(ply: int, encoded: int) -> void:
	if ply < 0 or ply >= MAX_SEARCH_PLY:
		return
	var base: int = ply * KILLER_SLOTS_PER_PLY
	if _killer_moves[base] != encoded:
		_killer_moves[base + 1] = _killer_moves[base]
		_killer_moves[base] = encoded


func _promote_move(moves: PackedInt32Array, count: int, target_encoded: int) -> void:
	for i: int in range(1, count):
		if moves[i] == target_encoded:
			var tmp: int = moves[i]
			for j: int in range(i, 0, -1):
				moves[j] = moves[j - 1]
			moves[0] = tmp
			return


func _insertion_sort_moves(moves: PackedInt32Array, scores: PackedInt32Array, count: int) -> void:
	for i: int in range(1, count):
		var key_move: int = moves[i]
		var key_score: int = scores[i]
		var j: int = i - 1
		while j >= 0 and scores[j] < key_score:
			moves[j + 1] = moves[j]
			scores[j + 1] = scores[j]
			j -= 1
		moves[j + 1] = key_move
		scores[j + 1] = key_score


func _generate_internal_moves(out_moves: PackedInt32Array) -> int:
	var count: int = 0
	if _active_target != UltimateBoard.FREE_MOVE:
		if _sub_states[_active_target] == UltimateBoard.OPEN:
			var base: int = _active_target * UltimateBoard.CELLS_PER_SUB_BOARD
			for c: int in range(UltimateBoard.CELLS_PER_SUB_BOARD):
				if _cells[base + c] == UltimateBoard.EMPTY:
					out_moves[count] = base + c
					count += 1
			return count
		return 0

	for sb: int in range(UltimateBoard.SUB_BOARD_COUNT):
		if _sub_states[sb] != UltimateBoard.OPEN:
			continue
		var base: int = sb * UltimateBoard.CELLS_PER_SUB_BOARD
		for c: int in range(UltimateBoard.CELLS_PER_SUB_BOARD):
			if _cells[base + c] == UltimateBoard.EMPTY:
				out_moves[count] = base + c
				count += 1
	return count


## Applies `(sb, cell)` for `mover` onto internal scratch arrays.
## Returns `0` for ongoing, `1` for macro win by `mover`, and `2` for macro draw.
func _make_internal_move(sb: int, cell: int, mover: int) -> int:
	var flat: int = sb * UltimateBoard.CELLS_PER_SUB_BOARD + cell
	_cells[flat] = mover
	_sub_filled_counts[sb] += 1

	var sub_closed: bool = false
	var sub_won: bool = false
	if _move_won_line_already_placed(sb, cell, mover):
		_sub_states[sb] = UltimateBoard.WON_X if mover == UltimateBoard.PLAYER_X else UltimateBoard.WON_O
		_open_sub_count -= 1
		sub_closed = true
		sub_won = true
	elif _sub_filled_counts[sb] == UltimateBoard.CELLS_PER_SUB_BOARD:
		_sub_states[sb] = UltimateBoard.DRAW
		_open_sub_count -= 1
		sub_closed = true

	if sub_won and _macro_won_line_already_placed(sb, mover):
		_active_target = UltimateBoard.FREE_MOVE
		return 1

	if sub_closed and _open_sub_count == 0:
		_active_target = UltimateBoard.FREE_MOVE
		return 2

	if _sub_states[cell] == UltimateBoard.OPEN:
		_active_target = cell
	else:
		_active_target = UltimateBoard.FREE_MOVE
	return 0


func _unmake_internal_move(
	sb: int,
	cell: int,
	prev_target: int,
	prev_sub_state: int,
	prev_open_subs: int,
	prev_filled: int
) -> void:
	_cells[sb * UltimateBoard.CELLS_PER_SUB_BOARD + cell] = UltimateBoard.EMPTY
	_sub_states[sb] = prev_sub_state
	_open_sub_count = prev_open_subs
	_sub_filled_counts[sb] = prev_filled
	_active_target = prev_target


func _score_move_for_ordering(
	sb: int,
	cell: int,
	player: int,
	opp: int,
	is_expert: bool,
	preferred_move: int,
	ply: int
) -> int:
	var encoded: int = sb * UltimateBoard.CELLS_PER_SUB_BOARD + cell
	if encoded == preferred_move:
		return 1000000

	var score: int = POSITION_WEIGHTS[cell] * 8 + POSITION_WEIGHTS[sb] * 6
	var wins_sub: bool = _move_wins_sub_board(sb, cell, player)
	var blocks_sub: bool = _move_wins_sub_board(sb, cell, opp)

	if wins_sub:
		if _sub_win_completes_macro(sb, player):
			return 950000
		score += 4000 + POSITION_WEIGHTS[sb] * 120
		if _sub_win_creates_macro_two(sb, player):
			score += 2200
		if _sub_win_blocks_opponent_macro_two(sb, opp):
			score += 2600

	if blocks_sub:
		if _sub_win_completes_macro(sb, opp):
			score += 25000
		else:
			score += 2400
			if _sub_win_creates_macro_two(sb, opp):
				score += 2000

	if is_expert and ply >= 0 and ply < MAX_SEARCH_PLY:
		var kbase: int = ply * KILLER_SLOTS_PER_PLY
		if _killer_moves[kbase] == encoded:
			score += 1800
		elif _killer_moves[kbase + 1] == encoded:
			score += 1200

	# Check routing destination safety after this move.
	var routes_to_closed: bool = (cell == sb and wins_sub) or (cell == sb and _sub_filled_counts[sb] == 8) or (_sub_states[cell] != UltimateBoard.OPEN)
	if routes_to_closed:
		score -= 1200 if is_expert else 800
	elif _has_immediate_local_win(cell, opp):
		score -= 900 if is_expert else 600
		if _sub_win_completes_macro(cell, opp):
			score -= 30000

	if not wins_sub and _count_local_twos_created(sb, cell, player) > 0:
		score += 450

	return score


## Static board evaluation from `side_to_move`'s perspective (strictly negamax-symmetric).
func _evaluate_position(side_to_move: int, ply: int, is_expert: bool) -> int:
	var x_won_lines_mask: int = 0
	var o_won_lines_mask: int = 0
	var x_macro_two_lines: int = 0
	var o_macro_two_lines: int = 0
	var x_threat_boards_mask: int = 0
	var o_threat_boards_mask: int = 0
	var x_macro_score: int = 0
	var o_macro_score: int = 0

	var macro_two_weight: int = 2400 if is_expert else 1800
	var macro_one_weight: int = 320 if is_expert else 250
	var board_captured_weight: int = 440 if is_expert else 400
	var board_dead_weight: int = 120

	# Track open sub-board immediate wins so macro threat evaluation can inspect them.
	var x_local_win_mask: int = 0
	var o_local_win_mask: int = 0

	for sb: int in range(UltimateBoard.SUB_BOARD_COUNT):
		if _sub_states[sb] != UltimateBoard.OPEN:
			continue
		var base: int = sb * UltimateBoard.CELLS_PER_SUB_BOARD
		var x_twos: int = 0
		var o_twos: int = 0
		var x_ones: int = 0
		var o_ones: int = 0
		var x_pos: int = 0
		var o_pos: int = 0
		var x_win_cells_mask: int = 0
		var o_win_cells_mask: int = 0

		for c: int in range(UltimateBoard.CELLS_PER_SUB_BOARD):
			var mark: int = _cells[base + c]
			if mark == UltimateBoard.PLAYER_X:
				x_pos += POSITION_WEIGHTS[c]
			elif mark == UltimateBoard.PLAYER_O:
				o_pos += POSITION_WEIGHTS[c]

		for li: int in range(8):
			var lx: int = LINE_A[li]
			var ly: int = LINE_B[li]
			var lz: int = LINE_C[li]
			var a: int = _cells[base + lx]
			var b: int = _cells[base + ly]
			var c_val: int = _cells[base + lz]
			var x_cnt: int = 0
			var o_cnt: int = 0
			var empty_idx: int = UltimateBoard.UNSET_INDEX

			if a == UltimateBoard.PLAYER_X:
				x_cnt += 1
			elif a == UltimateBoard.PLAYER_O:
				o_cnt += 1
			else:
				empty_idx = lx

			if b == UltimateBoard.PLAYER_X:
				x_cnt += 1
			elif b == UltimateBoard.PLAYER_O:
				o_cnt += 1
			else:
				empty_idx = ly

			if c_val == UltimateBoard.PLAYER_X:
				x_cnt += 1
			elif c_val == UltimateBoard.PLAYER_O:
				o_cnt += 1
			else:
				empty_idx = lz

			if x_cnt > 0 and o_cnt > 0:
				continue
			if x_cnt == 2:
				x_twos += 1
				if empty_idx != UltimateBoard.UNSET_INDEX:
					x_win_cells_mask |= (1 << empty_idx)
			elif x_cnt == 1:
				x_ones += 1
			elif o_cnt == 2:
				o_twos += 1
				if empty_idx != UltimateBoard.UNSET_INDEX:
					o_win_cells_mask |= (1 << empty_idx)
			elif o_cnt == 1:
				o_ones += 1

		if x_twos > 0:
			x_local_win_mask |= (1 << sb)
		if o_twos > 0:
			o_local_win_mask |= (1 << sb)

		var x_local_val: int = x_twos * 150 + x_ones * 22 + x_pos * 10
		var o_local_val: int = o_twos * 150 + o_ones * 22 + o_pos * 10

		if is_expert:
			if _popcount_9(x_win_cells_mask) >= 2:
				x_local_val += 280
			if _popcount_9(o_win_cells_mask) >= 2:
				o_local_val += 280

		_x_local_scores[sb] = x_local_val
		_o_local_scores[sb] = o_local_val

	# Inspect all 8 macro winning lines (dead lines with DRAW or both marks contribute 0).
	for li: int in range(8):
		var lx: int = LINE_A[li]
		var ly: int = LINE_B[li]
		var lz: int = LINE_C[li]
		var sa: int = _sub_states[lx]
		var sb_st: int = _sub_states[ly]
		var sc: int = _sub_states[lz]

		if sa == UltimateBoard.DRAW or sb_st == UltimateBoard.DRAW or sc == UltimateBoard.DRAW:
			continue

		var x_cnt: int = 0
		var o_cnt: int = 0
		var open_sb: int = UltimateBoard.UNSET_INDEX

		if sa == UltimateBoard.WON_X:
			x_cnt += 1
		elif sa == UltimateBoard.WON_O:
			o_cnt += 1
		else:
			open_sb = lx

		if sb_st == UltimateBoard.WON_X:
			x_cnt += 1
		elif sb_st == UltimateBoard.WON_O:
			o_cnt += 1
		else:
			open_sb = ly

		if sc == UltimateBoard.WON_X:
			x_cnt += 1
		elif sc == UltimateBoard.WON_O:
			o_cnt += 1
		else:
			open_sb = lz

		if x_cnt > 0 and o_cnt > 0:
			continue

		var line_mask: int = (1 << lx) | (1 << ly) | (1 << lz)
		if o_cnt == 0:
			x_won_lines_mask |= line_mask
			if x_cnt == 2:
				x_macro_two_lines += 1
				x_threat_boards_mask |= (1 << open_sb)
				x_macro_score += macro_two_weight
				if is_expert and ((x_local_win_mask & (1 << open_sb)) != 0):
					x_macro_score += 1350
			elif x_cnt == 1:
				x_macro_score += macro_one_weight

		if x_cnt == 0:
			o_won_lines_mask |= line_mask
			if o_cnt == 2:
				o_macro_two_lines += 1
				o_threat_boards_mask |= (1 << open_sb)
				o_macro_score += macro_two_weight
				if is_expert and ((o_local_win_mask & (1 << open_sb)) != 0):
					o_macro_score += 1350
			elif o_cnt == 1:
				o_macro_score += macro_one_weight

	# Expert macro fork detection (multiple simultaneous live 2-in-a-row macro lines).
	if is_expert:
		var x_distinct_threats: int = _popcount_9(x_threat_boards_mask)
		var o_distinct_threats: int = _popcount_9(o_threat_boards_mask)
		if x_distinct_threats >= 2:
			x_macro_score += 2200
		elif x_macro_two_lines >= 2:
			x_macro_score += 450

		if o_distinct_threats >= 2:
			o_macro_score += 2200
		elif o_macro_two_lines >= 2:
			o_macro_score += 450

	# Check exact immediate 1-ply macro win for the player to move before adding heuristic weights.
	var side_local_win_mask: int = x_local_win_mask if side_to_move == UltimateBoard.PLAYER_X else o_local_win_mask
	var side_threat_mask: int = x_threat_boards_mask if side_to_move == UltimateBoard.PLAYER_X else o_threat_boards_mask
	if _active_target == UltimateBoard.FREE_MOVE:
		if (side_local_win_mask & side_threat_mask) != 0:
			return WIN_SCORE - (ply + 1)
	else:
		var target_bit: int = 1 << _active_target
		if (side_local_win_mask & target_bit) != 0 and (side_threat_mask & target_bit) != 0:
			return WIN_SCORE - (ply + 1)

	# Aggregate captured sub-board values and scaled open sub-board progress.
	for sb: int in range(UltimateBoard.SUB_BOARD_COUNT):
		var st: int = _sub_states[sb]
		var bit: int = 1 << sb
		var pos_w: int = POSITION_WEIGHTS[sb]
		var x_live: bool = (x_won_lines_mask & bit) != 0
		var o_live: bool = (o_won_lines_mask & bit) != 0

		if st == UltimateBoard.WON_X:
			if is_expert and not x_live:
				x_macro_score += board_dead_weight * pos_w
			else:
				x_macro_score += board_captured_weight * pos_w
		elif st == UltimateBoard.WON_O:
			if is_expert and not o_live:
				o_macro_score += board_dead_weight * pos_w
			else:
				o_macro_score += board_captured_weight * pos_w
		elif st == UltimateBoard.OPEN:
			var x_scale: int = pos_w
			var o_scale: int = pos_w
			if is_expert:
				if not x_live:
					x_scale = 1
				elif (x_threat_boards_mask & bit) != 0:
					x_scale += 3
				if not o_live:
					o_scale = 1
				elif (o_threat_boards_mask & bit) != 0:
					o_scale += 3
			x_macro_score += (_x_local_scores[sb] * x_scale) / 3
			o_macro_score += (_o_local_scores[sb] * o_scale) / 3

	var net_x_score: int = x_macro_score - o_macro_score
	var score: int = net_x_score if side_to_move == UltimateBoard.PLAYER_X else -net_x_score

	# Routing and tempo bonus strictly for `side_to_move`.
	if _active_target == UltimateBoard.FREE_MOVE:
		score += 420 if is_expert else 280
		if side_local_win_mask != 0:
			score += 360 if is_expert else 220
			if is_expert:
				var live_mask: int = x_won_lines_mask if side_to_move == UltimateBoard.PLAYER_X else o_won_lines_mask
				if (side_local_win_mask & live_mask) != 0:
					score += 240
	else:
		var target_bit: int = 1 << _active_target
		if (side_local_win_mask & target_bit) != 0:
			score += 340 if is_expert else 200
			if is_expert:
				var live_mask: int = x_won_lines_mask if side_to_move == UltimateBoard.PLAYER_X else o_won_lines_mask
				if (live_mask & target_bit) != 0:
					score += 220
		elif is_expert:
			var mover_local: int = _x_local_scores[_active_target] if side_to_move == UltimateBoard.PLAYER_X else _o_local_scores[_active_target]
			var enemy_local: int = _o_local_scores[_active_target] if side_to_move == UltimateBoard.PLAYER_X else _x_local_scores[_active_target]
			if enemy_local > mover_local + 120:
				score -= 80

	return score


func _popcount_9(mask: int) -> int:
	var c: int = 0
	var m: int = mask & 511
	while m != 0:
		m &= (m - 1)
		c += 1
	return c


func _move_wins_sub_board(sb: int, cell: int, player: int) -> bool:
	if _sub_states[sb] != UltimateBoard.OPEN:
		return false
	var base: int = sb * UltimateBoard.CELLS_PER_SUB_BOARD
	var lines: Array = LINES_THROUGH_INDEX[cell]
	for idx_variant: Variant in lines:
		var li: int = idx_variant as int
		var lx: int = LINE_A[li]
		var ly: int = LINE_B[li]
		var lz: int = LINE_C[li]
		var a: int = player if lx == cell else _cells[base + lx]
		var b: int = player if ly == cell else _cells[base + ly]
		var c: int = player if lz == cell else _cells[base + lz]
		if a == player and b == player and c == player:
			return true
	return false


func _move_won_line_already_placed(sb: int, cell: int, player: int) -> bool:
	var base: int = sb * UltimateBoard.CELLS_PER_SUB_BOARD
	var lines: Array = LINES_THROUGH_INDEX[cell]
	for idx_variant: Variant in lines:
		var li: int = idx_variant as int
		if _cells[base + LINE_A[li]] == player and _cells[base + LINE_B[li]] == player and _cells[base + LINE_C[li]] == player:
			return true
	return false


func _macro_won_line_already_placed(sb: int, player: int) -> bool:
	var target_state: int = UltimateBoard.WON_X if player == UltimateBoard.PLAYER_X else UltimateBoard.WON_O
	var lines: Array = LINES_THROUGH_INDEX[sb]
	for idx_variant: Variant in lines:
		var li: int = idx_variant as int
		if _sub_states[LINE_A[li]] == target_state and _sub_states[LINE_B[li]] == target_state and _sub_states[LINE_C[li]] == target_state:
			return true
	return false


func _sub_win_completes_macro(sb: int, player: int) -> bool:
	var target_state: int = UltimateBoard.WON_X if player == UltimateBoard.PLAYER_X else UltimateBoard.WON_O
	var lines: Array = LINES_THROUGH_INDEX[sb]
	for idx_variant: Variant in lines:
		var li: int = idx_variant as int
		var lx: int = LINE_A[li]
		var ly: int = LINE_B[li]
		var lz: int = LINE_C[li]
		var a: int = target_state if lx == sb else _sub_states[lx]
		var b: int = target_state if ly == sb else _sub_states[ly]
		var c: int = target_state if lz == sb else _sub_states[lz]
		if a == target_state and b == target_state and c == target_state:
			return true
	return false


func _sub_win_creates_macro_two(sb: int, player: int) -> bool:
	var target_state: int = UltimateBoard.WON_X if player == UltimateBoard.PLAYER_X else UltimateBoard.WON_O
	var lines: Array = LINES_THROUGH_INDEX[sb]
	for idx_variant: Variant in lines:
		var li: int = idx_variant as int
		var lx: int = LINE_A[li]
		var ly: int = LINE_B[li]
		var lz: int = LINE_C[li]
		var a: int = target_state if lx == sb else _sub_states[lx]
		var b: int = target_state if ly == sb else _sub_states[ly]
		var c: int = target_state if lz == sb else _sub_states[lz]
		var owned: int = 0
		var open_cnt: int = 0
		if a == target_state:
			owned += 1
		elif a == UltimateBoard.OPEN:
			open_cnt += 1
		if b == target_state:
			owned += 1
		elif b == UltimateBoard.OPEN:
			open_cnt += 1
		if c == target_state:
			owned += 1
		elif c == UltimateBoard.OPEN:
			open_cnt += 1
		if owned == 2 and open_cnt == 1:
			return true
	return false


func _sub_win_blocks_opponent_macro_two(sb: int, opp: int) -> bool:
	var opp_state: int = UltimateBoard.WON_X if opp == UltimateBoard.PLAYER_X else UltimateBoard.WON_O
	var lines: Array = LINES_THROUGH_INDEX[sb]
	for idx_variant: Variant in lines:
		var li: int = idx_variant as int
		var a: int = _sub_states[LINE_A[li]]
		var b: int = _sub_states[LINE_B[li]]
		var c: int = _sub_states[LINE_C[li]]
		var opp_cnt: int = 0
		var open_cnt: int = 0
		if a == opp_state:
			opp_cnt += 1
		elif a == UltimateBoard.OPEN:
			open_cnt += 1
		if b == opp_state:
			opp_cnt += 1
		elif b == UltimateBoard.OPEN:
			open_cnt += 1
		if c == opp_state:
			opp_cnt += 1
		elif c == UltimateBoard.OPEN:
			open_cnt += 1
		if opp_cnt == 2 and open_cnt == 1:
			return true
	return false


func _count_local_twos_created(sb: int, cell: int, player: int) -> int:
	if _sub_states[sb] != UltimateBoard.OPEN:
		return 0
	var base: int = sb * UltimateBoard.CELLS_PER_SUB_BOARD
	var created: int = 0
	var lines: Array = LINES_THROUGH_INDEX[cell]
	for idx_variant: Variant in lines:
		var li: int = idx_variant as int
		var lx: int = LINE_A[li]
		var ly: int = LINE_B[li]
		var lz: int = LINE_C[li]
		var a: int = player if lx == cell else _cells[base + lx]
		var b: int = player if ly == cell else _cells[base + ly]
		var c: int = player if lz == cell else _cells[base + lz]
		var own: int = 0
		var empty_cnt: int = 0
		if a == player:
			own += 1
		elif a == UltimateBoard.EMPTY:
			empty_cnt += 1
		if b == player:
			own += 1
		elif b == UltimateBoard.EMPTY:
			empty_cnt += 1
		if c == player:
			own += 1
		elif c == UltimateBoard.EMPTY:
			empty_cnt += 1
		if own == 2 and empty_cnt == 1:
			created += 1
	return created


func _count_local_twos_in_board(sb: int, player: int) -> int:
	if _sub_states[sb] != UltimateBoard.OPEN:
		return 0
	var base: int = sb * UltimateBoard.CELLS_PER_SUB_BOARD
	var twos: int = 0
	for li: int in range(8):
		var a: int = _cells[base + LINE_A[li]]
		var b: int = _cells[base + LINE_B[li]]
		var c: int = _cells[base + LINE_C[li]]
		var own: int = 0
		var empty_cnt: int = 0
		if a == player:
			own += 1
		elif a == UltimateBoard.EMPTY:
			empty_cnt += 1
		if b == player:
			own += 1
		elif b == UltimateBoard.EMPTY:
			empty_cnt += 1
		if c == player:
			own += 1
		elif c == UltimateBoard.EMPTY:
			empty_cnt += 1
		if own == 2 and empty_cnt == 1:
			twos += 1
	return twos


func _has_immediate_local_win(sb: int, player: int) -> bool:
	if _sub_states[sb] != UltimateBoard.OPEN:
		return false
	var base: int = sb * UltimateBoard.CELLS_PER_SUB_BOARD
	for li: int in range(8):
		var a: int = _cells[base + LINE_A[li]]
		var b: int = _cells[base + LINE_B[li]]
		var c: int = _cells[base + LINE_C[li]]
		var own: int = 0
		var empty_cnt: int = 0
		if a == player:
			own += 1
		elif a == UltimateBoard.EMPTY:
			empty_cnt += 1
		if b == player:
			own += 1
		elif b == UltimateBoard.EMPTY:
			empty_cnt += 1
		if c == player:
			own += 1
		elif c == UltimateBoard.EMPTY:
			empty_cnt += 1
		if own == 2 and empty_cnt == 1:
			return true
	return false


func _player_has_any_local_win(player: int) -> bool:
	for sb: int in range(UltimateBoard.SUB_BOARD_COUNT):
		if _sub_states[sb] == UltimateBoard.OPEN and _has_immediate_local_win(sb, player):
			return true
	return false


func _has_immediate_macro_win(player: int) -> bool:
	if _active_target != UltimateBoard.FREE_MOVE:
		return (
			_sub_states[_active_target] == UltimateBoard.OPEN
			and _sub_win_completes_macro(_active_target, player)
			and _has_immediate_local_win(_active_target, player)
		)

	for sb: int in range(UltimateBoard.SUB_BOARD_COUNT):
		if (
			_sub_states[sb] == UltimateBoard.OPEN
			and _sub_win_completes_macro(sb, player)
			and _has_immediate_local_win(sb, player)
		):
			return true
	return false
