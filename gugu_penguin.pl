/* ============================================================================
 * Gugu Penguin: HomeOS Heist
 * A Japanese Sunlit 2.5D Micro-World Text & Visual Adventure in SWI-Prolog
 * with Collaborative STRIPS PDDL Adversaries (Pyperplan)
 *
 * Usage:
 *   ?- [gugu_penguin].
 *   ?- start.       % Play in terminal (ASCII 2.5D map + full CLI commands)
 *   ?- start_web.   % Launch embedded visual Web UI at http://localhost:8080
 * ============================================================================ */

:- use_module(library(lists)).
:- use_module(library(random)).
:- use_module(library(process)).
:- use_module(library(readutil)).
:- use_module(library(pcre)).

:- discontiguous perform_player_action/3.

:- dynamic
    game_dir/1,
    pyperplan_override/1,
    gugu_at/1,
    drone_at/1,
    roomba_at/1,
    drone_stun/1,
    roomba_stun/1,
    gate_state/3,
    gate_jammed/2,
    room_scanned/1,
    hub_status/1,
    item_at/2,
    inventory/1,
    delivered_items/1,
    stamina/1,
    turns_left/1,
    turn_number/1,
    alert_level/1,
    gugu_hidden/1,
    game_status/1,
    ai_phase/1,
    current_plan/1,
    debug_mode/1,
    event_log/1,
    last_ai_trace/1,
    last_player_msg/1.

/* Capture source directory on load so PDDL files resolve from any CWD */
:- ( prolog_load_context(directory, Dir)
   -> retractall(game_dir(_)), assertz(game_dir(Dir))
   ;  working_directory(Dir, Dir), retractall(game_dir(_)), assertz(game_dir(Dir))
   ).

/* Load visual Web UI module if present */
:- catch(use_module(gugu_web_ui), _, true).

/* ============================================================================
 * 1. STATIC WORLD KNOWLEDGE BASE (2.5D TOPOLOGY, ITEMS, RECIPES)
 * ============================================================================ */

max_carry_weight(300).
max_climb_weight(150).
max_stamina(24).
initial_turns(24).

room_layer(gugu_den,  nest).
room_layer(tatami_floor,  floor).
room_layer(hallway,       floor).
room_layer(study_floor,   floor).
room_layer(living_floor,  floor).
room_layer(kitchen_floor, floor).
room_layer(study_shelf,   high).
room_layer(sofa_top,      high).
room_layer(counter_top,   high).

room_info(gugu_den, 'Gugu''s Den',
    'Cozy cedar hideout beneath the tatami. Deliver snacks or rest (+6 stamina).').
room_info(tatami_floor, 'Tatami Floor',
    'Warm woven tatami. Down: Gugu''s Den · North: Gate G1 · East: Metal Duct (<=150g).').
room_info(hallway, 'Hallway',
    'Smart Hub breaker & Maru-Bot dock. North: Study · East: Tatami.').
room_info(study_floor, 'Study Floor',
    'Quiet wood floor under the bookshelf. Up: Study Shelf (<=150g).').
room_info(living_floor, 'Living Room',
    'Central rug between Gate G1 (South) & Gate G2 (East). Up: Sofa Top.').
room_info(kitchen_floor, 'Kitchen Floor',
    'Cool tiles smelling of dried fish. West: Gate G2 · South: Metal Duct (<=150g).').
room_info(study_shelf, 'Study Shelf',
    'High wooden ledge safe from Maru-Bot. East: Sofa Top · Down: Study.').
room_info(sofa_top, 'Sofa Top',
    'Plush cushions overlooking Living Room. West: Shelf · East: Counter.').
room_info(counter_top, 'Kitchen Counter',
    'Sunlit counter safe from Maru-Bot. West: Sofa Top · Down: Kitchen.').

/* Player directional topology: player_edge(From, Dir, To, LinkType)
 * LinkType: nest | floor | gate | crack | high | climb */
player_edge(gugu_den,  up,   tatami_floor,  nest).
player_edge(tatami_floor,  down, gugu_den,  nest).

player_edge(tatami_floor,  w,    hallway,       floor).
player_edge(hallway,       e,    tatami_floor,  floor).
player_edge(hallway,       n,    study_floor,   floor).
player_edge(study_floor,   s,    hallway,       floor).
player_edge(study_floor,   e,    living_floor,  floor).
player_edge(living_floor,  w,    study_floor,   floor).

player_edge(tatami_floor,  n,    living_floor,  gate).
player_edge(living_floor,  s,    tatami_floor,  gate).
player_edge(living_floor,  e,    kitchen_floor, gate).
player_edge(kitchen_floor, w,    living_floor,  gate).

player_edge(tatami_floor,  e,    kitchen_floor, crack).
player_edge(kitchen_floor, s,    tatami_floor,  crack).

player_edge(study_floor,   up,   study_shelf,   climb).
player_edge(study_shelf,   down, study_floor,   climb).
player_edge(living_floor,  up,   sofa_top,      climb).
player_edge(sofa_top,      down, living_floor,  climb).
player_edge(kitchen_floor, up,   counter_top,   climb).
player_edge(counter_top,   down, kitchen_floor, climb).

player_edge(study_shelf,   e,    sofa_top,      high).
player_edge(sofa_top,      w,    study_shelf,   high).
player_edge(sofa_top,      e,    counter_top,   high).
player_edge(counter_top,   w,    sofa_top,      high).

/* PDDL-aligned symmetric links */
floor_link(tatami_floor, hallway).
floor_link(hallway, tatami_floor).
floor_link(hallway, study_floor).
floor_link(study_floor, hallway).
floor_link(study_floor, living_floor).
floor_link(living_floor, study_floor).

gate_link(living_floor, tatami_floor).
gate_link(tatami_floor, living_floor).
gate_link(living_floor, kitchen_floor).
gate_link(kitchen_floor, living_floor).

air_link(A, B) :- floor_link(A, B).
air_link(A, B) :- gate_link(A, B).
air_link(study_shelf, sofa_top).
air_link(sofa_top, study_shelf).
air_link(sofa_top, counter_top).
air_link(counter_top, sofa_top).
air_link(study_shelf, study_floor).
air_link(study_floor, study_shelf).
air_link(sofa_top, living_floor).
air_link(living_floor, sofa_top).
air_link(counter_top, kitchen_floor).
air_link(kitchen_floor, counter_top).

/* Item catalog: item_spec(Id, DisplayName, WeightGrams, Category, Description) */
item_spec(dried_fish,    'Dried Fish Pack', 180, supply,
    'Hearty 180g bundle of dried niboshi fish! Exceeds 150g climb/duct limit — must take the ground route.').
item_spec(potato_chips, 'Crispy Potato Chips', 80, supply,
    'Crunchy 80g snack bag! Munching a chip on pickup restores +3 net stamina.').
item_spec(foil_scrap,      'Shiny Foil Wrapper',   5, material,
    'Light 5g candy foil. Craft with rubber_band -> flash_decoy (10g).').
item_spec(cotton_tuft,     'Soft Cotton Tuft',    10, material,
    'Fluffy 10g sofa stuffing. Craft with paperclip -> wheel_jammer (20g).').
item_spec(paperclip,       'Bent Paperclip',      10, material,
    'Sturdy 10g metal wire. Craft with cotton_tuft -> wheel_jammer, or rubber_band -> switch_hook.').
item_spec(rubber_band,     'Elastic Rubber Band',  5, material,
    'Stretchy 5g band. Craft with foil_scrap -> flash_decoy, or paperclip -> switch_hook.').
item_spec(flash_decoy,     'Flash Decoy Marble',  10, gadget,
    'Blinds Kumo-Cam Drone for 2 turns & clears room scan lock! (10g)').
item_spec(wheel_jammer,    'Wheel & Gate Jammer', 20, gadget,
    'Jams Maru-Bot for 2 full turns (if nearby), OR permanently wedges an adjacent smart gate in place! (20g)').
item_spec(switch_hook,     'Breaker Switch Hook', 15, gadget,
    'Trips the Smart Hub breaker at Hallway, OR toggles an adjacent unjammed smart gate! (15g)').

/* Crafting recipes: recipe(ResultGadget, IngredientList) */
recipe(flash_decoy,  [foil_scrap, rubber_band]).
recipe(wheel_jammer, [cotton_tuft, paperclip]).
recipe(switch_hook,  [paperclip, rubber_band]).

/* ============================================================================
 * 2. INITIALIZATION & DYNAMIC FACT MANAGEMENT
 * ============================================================================ */

init_world :-
    retractall(gugu_at(_)),
    retractall(drone_at(_)),
    retractall(roomba_at(_)),
    retractall(drone_stun(_)),
    retractall(roomba_stun(_)),
    retractall(gate_state(_, _, _)),
    retractall(gate_jammed(_, _)),
    retractall(room_scanned(_)),
    retractall(hub_status(_)),
    retractall(item_at(_, _)),
    retractall(inventory(_)),
    retractall(delivered_items(_)),
    retractall(stamina(_)),
    retractall(turns_left(_)),
    retractall(turn_number(_)),
    retractall(alert_level(_)),
    retractall(gugu_hidden(_)),
    retractall(game_status(_)),
    retractall(ai_phase(_)),
    retractall(current_plan(_)),
    retractall(event_log(_)),
    retractall(last_ai_trace(_)),
    retractall(last_player_msg(_)),
    ( debug_mode(_) -> true ; assertz(debug_mode(false)) ),

    assertz(gugu_at(gugu_den)),
    assertz(drone_at(study_shelf)),
    assertz(roomba_at(hallway)),
    assertz(drone_stun(0)),
    assertz(roomba_stun(0)),

    /* Gate G1 (living<->tatami) starts OPEN; Gate G2 (living<->kitchen) starts CLOSED */
    assertz(gate_state(living_floor, tatami_floor, open)),
    assertz(gate_state(living_floor, kitchen_floor, closed)),
    assertz(hub_status(online)),

    /* Place supplies & crafting materials (balanced for brisk tactical play) */
    assertz(item_at(dried_fish, kitchen_floor)),
    assertz(item_at(potato_chips, study_floor)),
    assertz(item_at(paperclip, tatami_floor)),
    assertz(item_at(rubber_band, hallway)),
    assertz(item_at(cotton_tuft, sofa_top)),
    assertz(item_at(foil_scrap, counter_top)),

    assertz(inventory([])),
    assertz(delivered_items([])),
    max_stamina(MaxS), assertz(stamina(MaxS)),
    initial_turns(T0), assertz(turns_left(T0)),
    assertz(turn_number(0)),
    assertz(alert_level(10)),
    assertz(gugu_hidden(false)),
    assertz(game_status(playing)),
    assertz(ai_phase(phase1_clean)),
    assertz(current_plan([])),
    assertz(event_log([])),
    assertz(last_player_msg('Gugu peeks out of her cozy hideout. Time to gather dried fish & chips!')),

    /* Generate initial default problem & compute default PDDL joint plan */
    generate_default_plan_on_start.

generate_default_plan_on_start :-
    pddl_path('adversary_problem.pddl', DefaultProb),
    write_problem_pddl(DefaultProb, [item_swept(dried_fish)]),
    run_planner_safe(DefaultProb, Result),
    ( Result = plan(Actions)
    -> set_plan(Actions),
       set_ai_trace(phase1_clean, 'Initial Default Plan', 'Ready', 'None', Actions),
       log_event('HomeOS awakened in Cleaning Mode! Default joint plan computed.')
    ;  set_plan([]),
       set_ai_trace(backup_patrol, 'Planner unavailable / No solution', 'Fallback', 'None', []),
       log_event('HomeOS started in local fallback patrol mode (Pyperplan unavailable).')
    ).

canonical_gate_pair(living_floor, tatami_floor).
canonical_gate_pair(living_floor, kitchen_floor).

/* Gate state symmetric helpers */
canonical_gate(A, B, living_floor, tatami_floor) :-
    ( (A == living_floor, B == tatami_floor) ; (A == tatami_floor, B == living_floor) ), !.
canonical_gate(A, B, living_floor, kitchen_floor) :-
    ( (A == living_floor, B == kitchen_floor) ; (A == kitchen_floor, B == living_floor) ), !.

is_gate_open(A, B) :-
    canonical_gate(A, B, G1, G2),
    gate_state(G1, G2, open).

is_gate_closed(A, B) :-
    canonical_gate(A, B, G1, G2),
    gate_state(G1, G2, closed).

is_gate_jammed(A, B) :-
    canonical_gate(A, B, G1, G2),
    gate_jammed(G1, G2).

set_gate_state(A, B, NewState) :-
    canonical_gate(A, B, G1, G2),
    retractall(gate_state(G1, G2, _)),
    assertz(gate_state(G1, G2, NewState)).

set_gate_jammed(A, B) :-
    canonical_gate(A, B, G1, G2),
    ( gate_jammed(G1, G2) -> true ; assertz(gate_jammed(G1, G2)) ).

/* ============================================================================
 * 3. START, INSTRUCTIONS, AND CLI COMMANDS
 * ============================================================================ */

start :-
    init_world,
    instructions,
    render_cli_screen, !.

reset_game :-
    start.

instructions :-
    nl,
    write('====================================================================='), nl,
    write('   GUGU PENGUIN: HOMEOS HEIST  (SWI-Prolog + PDDL STRIPS Edition)     '), nl,
    write('====================================================================='), nl,
    write('You are Gugu, a tiny clever penguin girl in a penguin hoodie in a sunlit Japanese house!'), nl,
    write('Goal (Win 1): Deliver BOTH dried_fish & potato_chips to den.'), nl,
    write('Goal (Win 2): Deliver dried_fish AND trip the Hallway Smart Hub!'), nl,
    write('Avoid: Maru-Bot vacuuming your snacks or scooping you into Catch-Box!'), nl,
    nl,
    write('Available Prolog commands:'), nl,
    write('  start.               -- Start or restart the game.'), nl,
    write('  start_web.           -- Launch visual 2.5D Web UI (localhost:8080).'), nl,
    write('  n. s. e. w.          -- Move North / South / East / West.'), nl,
    write('  up.  down.           -- Climb to high furniture / descend to floor.'), nl,
    write('  take(Item).          -- Pick up an item (max carry 300g).'), nl,
    write('  drop(Item).          -- Drop item (auto-delivers supplies in den).'), nl,
    write('  deliver.             -- Deposit all carried supplies in den.'), nl,
    write('  inv.                 -- Inspect inventory list, weights & recipes.'), nl,
    write('  craft(Gadget).       -- Craft flash_decoy / wheel_jammer / switch_hook.'), nl,
    write('  use(Gadget).         -- Use a crafted gadget against HomeOS.'), nl,
    write('  hide.                -- Try hiding in a celadon teacup cover (random roll).'), nl,
    write('  rest.                -- Wait 1 turn (restores +5 stamina in den).'), nl,
    write('  look.  map.          -- Inspect current room and 2.5D house map.'), nl,
    write('  debug_on. debug_off. -- Toggle live HomeOS PDDL planner trace.'), nl,
    write('  instructions.        -- Show this command list again.'), nl,
    write('  halt.                -- Quit SWI-Prolog.'), nl,
    write('====================================================================='), nl, nl.

debug_on :-
    retractall(debug_mode(_)), assertz(debug_mode(true)),
    write('[Debug] Live HomeOS PDDL planner trace ENABLED.'), nl,
    print_ai_debug_trace, !.

debug_off :-
    retractall(debug_mode(_)), assertz(debug_mode(false)),
    write('[Debug] Live HomeOS PDDL planner trace DISABLED.'), nl, !.

set_pyperplan(Path) :-
    retractall(pyperplan_override(_)),
    assertz(pyperplan_override(Path)),
    format('[Config] Pyperplan executable override set to: ~w~n', [Path]).

/* Movement shortcuts */
n    :- do_player_cmd(move(n)), !.
s    :- do_player_cmd(move(s)), !.
e    :- do_player_cmd(move(e)), !.
w    :- do_player_cmd(move(w)), !.
up   :- do_player_cmd(move(up)), !.
down :- do_player_cmd(move(down)), !.

take(Item)    :- do_player_cmd(take(Item)), !.
drop(Item)    :- do_player_cmd(drop(Item)), !.
deliver       :- do_player_cmd(deliver), !.
craft(Gadget) :- do_player_cmd(craft(Gadget)), !.
use(Gadget)   :- do_player_cmd(use(Gadget)), !.
hide          :- do_player_cmd(hide), !.
rest          :- do_player_cmd(rest), !.
wait          :- do_player_cmd(rest), !.

look :- render_cli_screen, !.
map  :- draw_ascii_map, !.
inv  :- print_inventory, !.
inventory :- print_inventory, !.

/* Wrapper used by both CLI and Web UI */
do_player_cmd(Action) :-
    execute_turn(Action, _Outcome),
    render_cli_screen, !.

/* ============================================================================
 * 4. TURN ENGINE & PLAYER ACTIONS (LIST INVENTORY, ARITHMETIC, RANDOMNESS)
 * ============================================================================ */

execute_turn(_, game_over) :-
    game_status(Status), Status \= playing, !,
    set_player_msg('The game has already ended. Enter start. to play again!').

execute_turn(Action, Outcome) :-
    retractall(event_log(_)), assertz(event_log([])),
    ( perform_player_action(Action, ConsumesTurn, Msg)
    -> set_player_msg(Msg),
       ( ConsumesTurn == true
       -> advance_turn_counters,
          check_win_conditions,
          ( game_status(playing)
          -> environmental_random_event,
             ai_turn,
             check_post_ai_conditions
          ;  true
          ),
          Outcome = ok
       ;  Outcome = no_turn
       )
    ;  set_player_msg('Action could not be performed.'),
       Outcome = invalid
    ).

/* --- Movement --- */
perform_player_action(move(Dir), ConsumesTurn, Msg) :-
    gugu_at(Here),
    ( player_edge(Here, Dir, There, LinkType)
    -> check_move_allowed(Here, There, LinkType, MoveCheck),
       ( MoveCheck == ok
       -> current_carry_weight(W),
          move_stamina_cost(LinkType, W, Cost),
          retractall(gugu_at(_)), assertz(gugu_at(There)),
          retractall(gugu_hidden(_)), assertz(gugu_hidden(false)),
          adjust_stamina(-Cost),
          ( room_layer(There, floor), carrying_item(dried_fish)
          -> adjust_alert(15)
          ;  true
          ),
          room_info(There, RoomTitle, _),
          format(atom(Msg0), 'Gugu waddled ~w to ~w (Stamina -~w).', [Dir, RoomTitle, Cost]),
          ( There == gugu_den
          -> adjust_stamina(3),
             stamina(NewSt),
             format(atom(Msg), '~w Safe in den (+3 stamina -> ~w)!', [Msg0, NewSt]),
             ( (carrying_item(dried_fish) ; carrying_item(potato_chips))
             -> log_event('Tip: You are home with winter supplies! Press F or click Deliver to stash them safely.')
             ;  true
             )
          ;  Msg = Msg0
          ),
          ConsumesTurn = true
       ;  MoveCheck = blocked(Reason),
          Msg = Reason,
          ConsumesTurn = false
       )
    ;  format(atom(Msg), 'Gugu cannot go ~w from here.', [Dir]),
       ConsumesTurn = false
    ).

check_move_allowed(Here, There, gate, Result) :- !,
    ( is_gate_open(Here, There)
    -> Result = ok
    ;  Result = blocked('The smart pet-gate is CLOSED! Use a switch_hook, wait for Kumo-Cam to open it, or take another route.')
    ).
check_move_allowed(Here, There, climb, Result) :- !,
    current_carry_weight(W),
    max_climb_weight(MaxC),
    ( (room_layer(Here, floor), room_layer(There, high), W > MaxC)
    -> format(atom(Reason), 'Too heavy to climb up! Carrying ~wg (climb limit is ~wg). Drop heavy items first.', [W, MaxC]),
       Result = blocked(Reason)
    ;  Result = ok
    ).
check_move_allowed(_, _, crack, Result) :- !,
    current_carry_weight(W),
    max_climb_weight(MaxC),
    ( W > MaxC
    -> format(atom(Reason), 'Too bulky for the metal duct! Carrying ~wg (limit is ~wg). Take the Living Room floor route!', [W, MaxC]),
       Result = blocked(Reason)
    ;  Result = ok
    ).
check_move_allowed(_, _, _, ok).

move_stamina_cost(climb, _, 2) :- !.
move_stamina_cost(_, W, 2) :- max_climb_weight(MaxC), W > MaxC, !.
move_stamina_cost(_, _, 1).

/* --- List-Based Inventory: Take / Drop / Deliver --- */
perform_player_action(take(Item), ConsumesTurn, Msg) :-
    gugu_at(Place),
    ( item_at(Item, Place)
    -> item_spec(Item, Name, Weight, _, _),
       current_carry_weight(CurW),
       max_carry_weight(MaxW),
       NewW is CurW + Weight,
       ( NewW =< MaxW
       -> retract(item_at(Item, Place)),
          inventory(Inv),
          item_spec(Item, _, Weight, Cat, _),
          NewInv = [item(Item, Weight, Cat) | Inv],
          retractall(inventory(_)), assertz(inventory(NewInv)),
          retractall(gugu_hidden(_)), assertz(gugu_hidden(false)),
          adjust_stamina(-1),
          ( Item == dried_fish -> adjust_alert(25) ; true ),
          ( Item == potato_chips
          -> adjust_stamina(4),
             stamina(BoostS),
             format(atom(Msg), 'Gugu picked up ~w (~wg) and munched a crispy chip (+3 net stamina -> ~w)! Carry: ~w/~wg.', [Name, Weight, BoostS, NewW, MaxW])
          ;  format(atom(Msg), 'Gugu picked up ~w (~wg). Total carry weight: ~w/~wg.', [Name, Weight, NewW, MaxW])
          ),
          ConsumesTurn = true
       ;  format(atom(Msg), 'Too heavy! ~w weighs ~wg (~w/~wg used).', [Name, Weight, CurW, MaxW]),
          ConsumesTurn = false
       )
    ;  format(atom(Msg), 'Gugu does not see ~w here.', [Item]),
       ConsumesTurn = false
    ).

perform_player_action(drop(Item), ConsumesTurn, Msg) :-
    inventory(Inv),
    ( select(item(Item, _, Cat), Inv, RestInv)
    -> retractall(inventory(_)), assertz(inventory(RestInv)),
       retractall(gugu_hidden(_)), assertz(gugu_hidden(false)),
       gugu_at(Place),
       ( (Place == gugu_den, Cat == supply)
       -> delivered_items(Del),
          retractall(delivered_items(_)),
          assertz(delivered_items([Item | Del])),
          item_spec(Item, Name, _, _, _),
          format(atom(Msg), 'Gugu safely stashed ~w inside the Gugu''s Den!', [Name])
       ;  assertz(item_at(Item, Place)),
          item_spec(Item, Name, _, _, _),
          format(atom(Msg), 'Gugu set down ~w here.', [Name])
       ),
       ConsumesTurn = true
    ;  format(atom(Msg), 'Gugu is not carrying ~w.', [Item]),
       ConsumesTurn = false
    ).

perform_player_action(deliver, ConsumesTurn, Msg) :-
    gugu_at(Place),
    ( Place == gugu_den
    -> inventory(Inv),
       partition(is_supply_entry, Inv, Supplies, Kept),
       ( Supplies \= []
       -> retractall(inventory(_)), assertz(inventory(Kept)),
          findall(Id, member(item(Id, _, _), Supplies), SupplyIds),
          delivered_items(OldDel),
          append(SupplyIds, OldDel, NewDel),
          retractall(delivered_items(_)), assertz(delivered_items(NewDel)),
          format(atom(Msg), 'Gugu safely delivered ~w into the Gugu''s Den!', [SupplyIds]),
          ConsumesTurn = true
       ;  Msg = 'Gugu has no winter supplies (dried_fish / potato_chips) to deliver right now.',
          ConsumesTurn = false
       )
    ;  Msg = 'You must return to the Gugu''s Den (down from Tatami Floor) to deliver supplies!',
       ConsumesTurn = false
    ).

is_supply_entry(item(_, _, supply)).

/* --- List-Based Crafting (quick tactical assembly: -1 stamina, 0 AI turns) --- */
perform_player_action(craft(Gadget), false, Msg) :-
    ( recipe(Gadget, NeededList)
    -> inventory(Inv),
       ( remove_ingredients(NeededList, Inv, RemainingInv)
       -> item_spec(Gadget, GName, GW, GCat, _),
          NewInv = [item(Gadget, GW, GCat) | RemainingInv],
          retractall(inventory(_)), assertz(inventory(NewInv)),
          adjust_stamina(-1),
          format(atom(Msg), 'Gugu quickly crafted ~w from ~w! (-1 stamina, ready to use!)', [GName, NeededList])
       ;  format(atom(Msg), 'Missing materials to craft ~w! Need: ~w.', [Gadget, NeededList])
       )
    ;  format(atom(Msg), 'Unknown recipe ~w. Valid: flash_decoy, wheel_jammer, switch_hook.', [Gadget])
    ).

remove_ingredients([], Inv, Inv).
remove_ingredients([Id | Rest], Inv, OutInv) :-
    select(item(Id, _, _), Inv, MidInv),
    remove_ingredients(Rest, MidInv, OutInv).

/* --- Tactical Gadgets (Direct Counterplay Against PDDL Plan!) --- */
perform_player_action(use(flash_decoy), ConsumesTurn, Msg) :- !,
    inventory(Inv),
    ( select(item(flash_decoy, _, _), Inv, RestInv)
    -> retractall(inventory(_)), assertz(inventory(RestInv)),
       retractall(gugu_hidden(_)), assertz(gugu_hidden(false)),
       retractall(room_scanned(_)),
       retractall(drone_stun(_)), assertz(drone_stun(2)),
       adjust_alert(-10),
       Msg = 'FLASH! Gugu tossed the Flash Decoy! Kumo-Cam is blinded for 2 full turns and all scan locks were cleared!',
       ConsumesTurn = true
    ;  Msg = 'Gugu does not have a flash_decoy (craft from foil_scrap + rubber_band).',
       ConsumesTurn = false
    ).

perform_player_action(use(wheel_jammer), ConsumesTurn, Msg) :- !,
    inventory(Inv),
    ( select(item(wheel_jammer, _, _), Inv, RestInv)
    -> gugu_at(Here),
       roomba_at(RPos),
       ( (Here == RPos ; floor_link(Here, RPos) ; gate_link(Here, RPos))
       -> retractall(inventory(_)), assertz(inventory(RestInv)),
          retractall(gugu_hidden(_)), assertz(gugu_hidden(false)),
          retractall(roomba_stun(_)), assertz(roomba_stun(2)),
          Msg = 'CLANK! Gugu jammed Maru-Bot''s wheels with the cotton-wire jammer! Maru-Bot is immobilized for 2 full turns!',
          ConsumesTurn = true
       ;  ( gate_link(Here, Other), is_gate_closed(Here, Other), \+ is_gate_jammed(Here, Other) )
       -> retractall(inventory(_)), assertz(inventory(RestInv)),
          retractall(gugu_hidden(_)), assertz(gugu_hidden(false)),
          set_gate_jammed(Here, Other),
          format(atom(Msg), 'WEDGED! Gugu permanently jammed the CLOSED smart gate (~w <-> ~w) shut!', [Here, Other]),
          ConsumesTurn = true
       ;  ( gate_link(Here, Other), is_gate_open(Here, Other), \+ is_gate_jammed(Here, Other) )
       -> retractall(inventory(_)), assertz(inventory(RestInv)),
          retractall(gugu_hidden(_)), assertz(gugu_hidden(false)),
          set_gate_jammed(Here, Other),
          format(atom(Msg), 'WEDGED! Gugu permanently propped the OPEN smart gate (~w <-> ~w) so Kumo-Cam cannot close it!', [Here, Other]),
          ConsumesTurn = true
       ;  Msg = 'No Maru-Bot nearby and no adjacent unjammed smart gate here!',
          ConsumesTurn = false
       )
    ;  Msg = 'Gugu does not have a wheel_jammer (craft from cotton_tuft + paperclip).',
       ConsumesTurn = false
    ).

perform_player_action(use(switch_hook), ConsumesTurn, Msg) :- !,
    inventory(Inv),
    ( select(item(switch_hook, _, _), Inv, RestInv)
    -> gugu_at(Here),
       ( (Here == hallway, hub_status(online))
       -> retractall(inventory(_)), assertz(inventory(RestInv)),
          retractall(gugu_hidden(_)), assertz(gugu_hidden(false)),
          retractall(hub_status(_)), assertz(hub_status(offline)),
          retractall(room_scanned(_)),
          forall((canonical_gate_pair(GA, GB), \+ is_gate_jammed(GA, GB)),
                 set_gate_state(GA, GB, open)),
          adjust_alert(-15),
          Msg = 'CLICK! Hallway Smart Hub is OFFLINE! Fail-safe unlocked all unjammed gates OPEN, Maru-Bot halted & scan locks cleared until Kumo-Cam reboots!',
          ConsumesTurn = true
       ;  ( gate_link(Here, Other), is_gate_closed(Here, Other), \+ is_gate_jammed(Here, Other) )
       -> retractall(inventory(_)), assertz(inventory(RestInv)),
          retractall(gugu_hidden(_)), assertz(gugu_hidden(false)),
          set_gate_state(Here, Other, open),
          format(atom(Msg), 'CLICK! Gugu hooked the manual release and OPENED smart gate (~w <-> ~w)!', [Here, Other]),
          ConsumesTurn = true
       ;  ( gate_link(Here, Other), is_gate_open(Here, Other), \+ is_gate_jammed(Here, Other) )
       -> retractall(inventory(_)), assertz(inventory(RestInv)),
          retractall(gugu_hidden(_)), assertz(gugu_hidden(false)),
          set_gate_state(Here, Other, closed),
          format(atom(Msg), 'CLICK! Gugu hooked the manual release and CLOSED smart gate (~w <-> ~w)!', [Here, Other]),
          ConsumesTurn = true
       ;  Msg = 'Use switch_hook at hallway (to trip the Smart Hub) or next to an unjammed Smart Gate (living_floor / kitchen_floor / tatami_floor)!',
          ConsumesTurn = false
       )
    ;  Msg = 'Gugu does not have a switch_hook (craft from paperclip + rubber_band).',
       ConsumesTurn = false
    ).

perform_player_action(use(Other), false, Msg) :-
    format(atom(Msg), '~w cannot be used directly. Craftable gadgets: flash_decoy, wheel_jammer, switch_hook.', [Other]).

/* --- Probabilistic Stealth (Randomness + Arithmetic) --- */
perform_player_action(hide, true, Msg) :-
    gugu_at(Here),
    ( room_layer(Here, floor)
    -> current_carry_weight(W),
       alert_level(Alert),
       RawP is 0.88 - (W * 0.002) - (Alert * 0.003),
       Prob is max(0.25, min(0.90, RawP)),
       random(Roll),
       adjust_stamina(-1),
       Pct is round(Prob * 100),
       ( Roll < Prob
       -> retractall(gugu_hidden(_)), assertz(gugu_hidden(true)),
          format(atom(Msg), 'Gugu ducked cleanly under a celadon teacup! Stealth succeeded (~w% chance) — shielded from capture this turn!', [Pct])
       ;  retractall(gugu_hidden(_)), assertz(gugu_hidden(false)),
          format(atom(Msg), 'Gugu bumped the teacup rim! Stealth failed (~w% chance) — still visible!', [Pct])
       )
    ;  retractall(gugu_hidden(_)), assertz(gugu_hidden(false)),
       Msg = 'Gugu is already safe off the floor (den or high shelf).'
    ).

/* --- Rest / Wait (Layered Stamina Recovery: Den +6, High Perch +3, Floor +2) --- */
perform_player_action(rest, true, Msg) :-
    gugu_at(Here),
    retractall(gugu_hidden(_)), assertz(gugu_hidden(false)),
    ( Here == gugu_den
    -> adjust_stamina(6),
       stamina(S),
       format(atom(Msg), 'Gugu curled up in the cedar den! Stamina +6 (now ~w).', [S])
    ;  room_layer(Here, high)
    -> adjust_stamina(3),
       stamina(S),
       format(atom(Msg), 'Gugu caught its breath safely up on the high perch! Stamina +3 (now ~w).', [S])
    ;  adjust_stamina(2),
       stamina(S),
       format(atom(Msg), 'Gugu paused quietly on the floor to catch its breath. Stamina +2 (now ~w).', [S])
    ).

/* --- Inventory & Arithmetic Helpers --- */
current_carry_weight(Total) :-
    inventory(Inv),
    inventory_weight(Inv, Total).

inventory_weight([], 0).
inventory_weight([item(_, W, _) | Rest], Total) :-
    inventory_weight(Rest, Sub),
    Total is W + Sub.

carrying_item(Id) :-
    inventory(Inv),
    member(item(Id, _, _), Inv).

adjust_stamina(Delta) :-
    stamina(S0),
    max_stamina(MaxS),
    S1 is max(0, min(MaxS, S0 + Delta)),
    retractall(stamina(_)),
    assertz(stamina(S1)).

adjust_alert(Delta) :-
    alert_level(A0),
    A1 is max(0, min(100, A0 + Delta)),
    retractall(alert_level(_)),
    assertz(alert_level(A1)).

advance_turn_counters :-
    turn_number(N0), N1 is N0 + 1,
    retractall(turn_number(_)), assertz(turn_number(N1)),
    turns_left(T0), T1 is T0 - 1,
    retractall(turns_left(_)), assertz(turns_left(T1)).

/* --- Environmental Uncertainty (Random Sunbeam Glare) --- */
environmental_random_event :-
    maybe(0.15),
    findall(R, room_scanned(R), Scanned),
    Scanned \= [], !,
    random_member(TargetR, Scanned),
    retractall(room_scanned(TargetR)),
    format(atom(Msg), '[Environment] Afternoon sunbeam glare off the window cleared Kumo-Cam''s scan lock in ~w!', [TargetR]),
    log_event(Msg).
environmental_random_event.

/* ============================================================================
 * 5. WIN & LOSE CONDITIONS (NON-CONTRADICTORY PRIORITY)
 * ============================================================================ */

check_win_conditions :-
    game_status(playing),
    delivered_items(Del),
    ( (member(dried_fish, Del), member(potato_chips, Del))
    -> retractall(game_status(_)),
       assertz(game_status(won('VICTORY (Full Winter Stash)! Gugu safely delivered BOTH the Dried Fish Pack and Crispy Potato Chips home!')))
    ;  (member(dried_fish, Del), hub_status(offline))
    -> retractall(game_status(_)),
       assertz(game_status(won('VICTORY (Smart Shutdown)! Gugu secured the Dried Fish Pack and put HomeOS to sleep!')))
    ;  true
    ), !.
check_win_conditions.

check_post_ai_conditions :-
    game_status(playing), !,
    turns_left(TL),
    stamina(St),
    ( TL =< 0
    -> retractall(game_status(_)),
       assertz(game_status(lost('DEFEAT (Time Up)! The homeowner returned home and Gugu had to retreat empty-pawed.')))
    ;  St =< 0
    -> retractall(game_status(_)),
       assertz(game_status(lost('DEFEAT (Exhausted)! Gugu ran out of stamina on the expedition.')))
    ;  true
    ).
check_post_ai_conditions.

/* ============================================================================
 * 6. PDDL-DRIVEN ADVERSARY ENGINE (PLAN EXECUTION, VALIDATION, DYNAMICS, BACKUP)
 * ============================================================================ */

ai_turn :-
    determine_desired_goal(DesiredPhase, DesiredGoals, GoalDesc),
    ai_phase(OldPhase),
    current_plan(CachedPlan),
    check_plan_replan_needed(OldPhase, DesiredPhase, CachedPlan, ReplanReason),
    ( ReplanReason \= none
    -> retractall(ai_phase(_)), assertz(ai_phase(DesiredPhase)),
       replan_with_backup(DesiredPhase, DesiredGoals, GoalDesc, ReplanReason)
    ;  execute_next_validated_action(DesiredPhase, DesiredGoals, GoalDesc)
    ),
    tick_stun_timers.

tick_stun_timers :-
    drone_stun(DS),
    ( DS > 0
    -> DS1 is DS - 1, retractall(drone_stun(_)), assertz(drone_stun(DS1)),
       ( DS1 == 0
       -> log_event('[HomeOS] Kumo-Cam Drone''s optical lens cleared and is back online!')
       ;  format(atom(M1), '[HomeOS] Kumo-Cam Drone is still blinded (~w turn left).', [DS1]), log_event(M1)
       )
    ;  true
    ),
    roomba_stun(RS),
    ( RS > 0
    -> RS1 is RS - 1, retractall(roomba_stun(_)), assertz(roomba_stun(RS1)),
       ( RS1 == 0
       -> log_event('[HomeOS] Maru-Bot shook off the wheel jammer and resumed operation!')
       ;  format(atom(M2), '[HomeOS] Maru-Bot''s wheels are still jammed (~w turn left).', [RS1]), log_event(M2)
       )
    ;  true
    ).

/* Determine strategic phase & dynamic PDDL goal based on live world state */
determine_desired_goal(phase2_contain, Goals, Desc) :-
    gugu_at(MPos),
    room_layer(MPos, floor),
    ( carrying_item(dried_fish)
    ; carrying_item(potato_chips)
    ; \+ item_at(dried_fish, _)
    ), !,
    ( ( (MPos == kitchen_floor ; MPos == living_floor),
        \+ is_gate_jammed(living_floor, tatami_floor) )
    -> Goals = [gate_closed(living_floor, tatami_floor), gugu_contained],
       Desc = 'Phase 2 (Containment + Seal G1 Escape Route)'
    ;  Goals = [gugu_contained],
       Desc = 'Phase 2 (Containment Mode: Scan & Scoop Gugu)'
    ).

determine_desired_goal(phase1_clean, [item_swept(dried_fish)], 'Phase 1 (Cleaning Mode: Vacuum Dried Fish Pack)') :-
    item_at(dried_fish, _), !.

determine_desired_goal(backup_secondary, [item_swept(potato_chips)], 'Secondary Target (Cleaning Mode: Vacuum Potato Chips)') :-
    item_at(potato_chips, _), !.

determine_desired_goal(backup_patrol, [], 'Patrol Mode (No reachable floor targets)').

/* Obsolete Plan & Phase Evolution Detector */
check_plan_replan_needed(OldPhase, NewPhase, _, Reason) :-
    OldPhase \= NewPhase, !,
    format(atom(Reason), 'Plan Evolution: ~w -> ~w', [OldPhase, NewPhase]).
check_plan_replan_needed(_, backup_patrol, _, 'No floor target; local patrol') :- !.
check_plan_replan_needed(_, _, [], 'Cached plan exhausted') :- !.
check_plan_replan_needed(_, phase2_contain, Plan, 'Obsolete Plan: Gugu moved to a new room') :-
    gugu_at(MPos),
    member(contain_gugu(_, PlannedRoom), Plan),
    PlannedRoom \= MPos, !.
check_plan_replan_needed(_, phase2_contain, Plan, 'Obsolete Plan: Gate G1 seal needed') :-
    gugu_at(MPos),
    (MPos == kitchen_floor ; MPos == living_floor),
    is_gate_open(living_floor, tatami_floor),
    \+ is_gate_jammed(living_floor, tatami_floor),
    \+ member(close_gate(_, living_floor, tatami_floor), Plan),
    \+ member(close_gate(_, tatami_floor, living_floor), Plan), !.
check_plan_replan_needed(_, _, Plan, 'Obsolete Plan: Smart Hub tripped OFFLINE — aborting to reboot Hub') :-
    hub_status(offline),
    \+ member(reboot_hub(_, _), Plan), !.
check_plan_replan_needed(_, _, _, none).

/* Execute next step of cached plan with strict live precondition validation */
execute_next_validated_action(Phase, Goals, GoalDesc) :-
    current_plan([NextAct | Rest]),
    validate_pddl_action(NextAct, ValResult),
    ( ValResult == valid
    -> apply_pddl_action(NextAct, Narrative),
       set_plan(Rest),
       log_event(Narrative),
       set_ai_trace(Phase, GoalDesc, 'VALID (Executed cached plan)', NextAct, Rest)
    ;  ValResult = illegal(Why),
       format(atom(FailMsg), '[Action Validation] Blocked illegal action ~w (~w). Triggering replan!', [NextAct, Why]),
       log_event(FailMsg),
       replan_with_backup(Phase, Goals, GoalDesc, Why)
    ).

/* Dynamic PDDL Replanning + Two-Tier Backup Plan Mechanism */
replan_with_backup(backup_patrol, _, GoalDesc, Reason) :- !,
    execute_local_backup_patrol(Reason, GoalDesc).

replan_with_backup(Phase, Goals, GoalDesc, ReplanReason) :-
    pddl_path('adversary_problem_live.pddl', LiveProb),
    write_problem_pddl(LiveProb, Goals),
    run_planner_safe(LiveProb, Result),
    ( Result = plan([FirstAct | Rest])
    -> validate_pddl_action(FirstAct, ValRes),
       ( ValRes == valid
       -> apply_pddl_action(FirstAct, Narrative),
          set_plan(Rest),
          length([FirstAct|Rest], Len),
          format(atom(RMsg), '[HomeOS Replan] ~w -> Computed new ~w-step joint plan.', [ReplanReason, Len]),
          log_event(RMsg),
          log_event(Narrative),
          set_ai_trace(Phase, GoalDesc, ReplanReason, FirstAct, Rest)
       ;  ValRes = illegal(Why),
          format(atom(VFail), '[Action Validation] Replanned action ~w blocked (~w). Entering backup patrol.', [FirstAct, Why]),
          log_event(VFail),
          execute_local_backup_patrol(Why, GoalDesc)
       )
    ;  /* NO SOLUTION -> Tier 1 Backup: fallback to simpler/secondary PDDL goal */
       format(atom(NoSolMsg), '[No Solution] Primary goal (~w) unsolvable! Trying Backup Plan Tier 1...', [GoalDesc]),
       log_event(NoSolMsg),
       try_backup_tier1(Phase, ReplanReason)
    ).

/* Tier 1 Backup Plan: downgrade PDDL goal */
try_backup_tier1(phase2_contain, _Reason) :-
    gugu_at(MPos), room_layer(MPos, floor),
    pddl_path('adversary_problem_live.pddl', LiveProb),
    write_problem_pddl(LiveProb, [gugu_contained]),
    run_planner_safe(LiveProb, plan([FirstAct | Rest])),
    validate_pddl_action(FirstAct, valid), !,
    retractall(ai_phase(_)), assertz(ai_phase(phase2_contain)),
    apply_pddl_action(FirstAct, Narrative),
    set_plan(Rest),
    log_event('[Backup Tier 1] Dropped gate-seal subgoal -> direct capture plan succeeded!'),
    log_event(Narrative),
    set_ai_trace(phase2_contain, 'Backup Tier 1: Direct Capture', 'Primary No Solution -> Downgraded Goal', FirstAct, Rest).

try_backup_tier1(_, _Reason) :-
    item_at(potato_chips, _),
    pddl_path('adversary_problem_live.pddl', LiveProb),
    write_problem_pddl(LiveProb, [item_swept(potato_chips)]),
    run_planner_safe(LiveProb, plan([FirstAct | Rest])),
    validate_pddl_action(FirstAct, valid), !,
    retractall(ai_phase(_)), assertz(ai_phase(backup_secondary)),
    apply_pddl_action(FirstAct, Narrative),
    set_plan(Rest),
    log_event('[Backup Tier 1] Switched target to Crispy Potato Chips in Study Floor!'),
    log_event(Narrative),
    set_ai_trace(backup_secondary, 'Backup Tier 1: Sweep Potato Chips', 'Primary No Solution -> Secondary Target', FirstAct, Rest).

try_backup_tier1(_, Reason) :-
    /* Tier 2 Backup Plan: local Prolog heuristic & random patrol (NEVER crashes!) */
    execute_local_backup_patrol(Reason, 'Backup Tier 2: Local Heuristic Patrol').

execute_local_backup_patrol(Reason, GoalDesc) :-
    retractall(ai_phase(_)), assertz(ai_phase(backup_patrol)),
    set_plan([]),
    ( drone_stun(0), hub_status(offline), drone_at(hallway)
    -> retractall(hub_status(_)), assertz(hub_status(online)),
       Act = reboot_hub(kumo_cam, hallway),
       log_event('[Backup Tier 2] Kumo-Cam rebooted the offline Smart Hub in Hallway!')
    ;  drone_stun(0), drone_at(DPos)
    -> findall(Next, air_link(DPos, Next), AirNeighbors),
       random_member(Pick, AirNeighbors),
       retractall(drone_at(_)), assertz(drone_at(Pick)),
       Act = patrol_drone(kumo_cam, DPos, Pick),
       format(atom(Msg), '[Backup Tier 2] Kumo-Cam autonomously patrolled from ~w to ~w.', [DPos, Pick]),
       log_event(Msg)
    ;  roomba_stun(0), hub_status(online), roomba_at(RPos)
    -> findall(Next, roomba_passable_neighbor(RPos, Next), FloorNeighbors),
       ( FloorNeighbors \= []
       -> random_member(Pick, FloorNeighbors),
          retractall(roomba_at(_)), assertz(roomba_at(Pick)),
          Act = patrol_roomba(maru_bot, RPos, Pick),
          format(atom(Msg), '[Backup Tier 2] Maru-Bot rolled on fallback patrol from ~w to ~w.', [RPos, Pick]),
          log_event(Msg)
       ;  Act = idle_wait,
          log_event('[Backup Tier 2] HomeOS robots paused awaiting path clearance.')
       )
    ;  Act = stunned_idle,
       log_event('[Backup Tier 2] Both HomeOS units are temporarily stunned and rebooting.')
    ),
    set_ai_trace(backup_patrol, GoalDesc, Reason, Act, []).

roomba_passable_neighbor(From, To) :- floor_link(From, To).
roomba_passable_neighbor(From, To) :- gate_link(From, To), is_gate_open(From, To).

/* ============================================================================
 * 7. STRICT PRECONDITION VALIDATOR & ACTION EXECUTOR (ALL 9 PDDL ACTIONS)
 * ============================================================================ */

validate_pddl_action(fly_drone(_, From, To), Result) :- !,
    ( drone_stun(S), S > 0 -> Result = illegal('Kumo-Cam Drone is blinded')
    ; \+ drone_at(From)    -> Result = illegal('Kumo-Cam is no longer at expected room')
    ; \+ air_link(From, To)-> Result = illegal('No air corridor between rooms')
    ; Result = valid
    ).

validate_pddl_action(move_roomba_free(_, From, To), Result) :- !,
    ( roomba_stun(S), S > 0  -> Result = illegal('Maru-Bot wheels are jammed')
    ; \+ hub_status(online)  -> Result = illegal('Smart Hub is OFFLINE (Maru-Bot halted)')
    ; \+ roomba_at(From)     -> Result = illegal('Maru-Bot is no longer at expected room')
    ; \+ floor_link(From, To)-> Result = illegal('No open floor corridor')
    ; Result = valid
    ).

validate_pddl_action(move_roomba_gated(_, From, To), Result) :- !,
    ( roomba_stun(S), S > 0  -> Result = illegal('Maru-Bot wheels are jammed')
    ; \+ hub_status(online)  -> Result = illegal('Smart Hub is OFFLINE (Maru-Bot halted)')
    ; \+ roomba_at(From)     -> Result = illegal('Maru-Bot is no longer at expected room')
    ; \+ gate_link(From, To) -> Result = illegal('Not a smart gate link')
    ; \+ is_gate_open(From, To) -> Result = illegal('Smart pet-gate is CLOSED')
    ; Result = valid
    ).

validate_pddl_action(open_gate(_, R1, R2), Result) :- !,
    ( drone_stun(S), S > 0      -> Result = illegal('Kumo-Cam Drone is blinded')
    ; \+ drone_at(R1)           -> Result = illegal('Kumo-Cam is not at gate room')
    ; \+ gate_link(R1, R2)      -> Result = illegal('No smart gate here')
    ; \+ is_gate_closed(R1, R2) -> Result = illegal('Smart gate is already open')
    ; is_gate_jammed(R1, R2)    -> Result = illegal('Smart gate is physically JAMMED')
    ; \+ hub_status(online)     -> Result = illegal('Smart Hub is OFFLINE')
    ; Result = valid
    ).

validate_pddl_action(close_gate(_, R1, R2), Result) :- !,
    ( drone_stun(S), S > 0      -> Result = illegal('Kumo-Cam Drone is blinded')
    ; \+ drone_at(R1)           -> Result = illegal('Kumo-Cam is not at gate room')
    ; \+ gate_link(R1, R2)      -> Result = illegal('No smart gate here')
    ; \+ is_gate_open(R1, R2)   -> Result = illegal('Smart gate is already closed')
    ; is_gate_jammed(R1, R2)    -> Result = illegal('Smart gate is physically JAMMED')
    ; \+ hub_status(online)     -> Result = illegal('Smart Hub is OFFLINE')
    ; Result = valid
    ).

validate_pddl_action(scan_room(_, R), Result) :- !,
    ( drone_stun(S), S > 0 -> Result = illegal('Kumo-Cam Drone is blinded')
    ; \+ hub_status(online)-> Result = illegal('Smart Hub is OFFLINE (scanner disabled)')
    ; \+ drone_at(R)       -> Result = illegal('Kumo-Cam is not in target room')
    ; room_scanned(R)      -> Result = illegal('Room is already scanned')
    ; Result = valid
    ).

validate_pddl_action(vacuum_item(_, Item, R), Result) :- !,
    ( roomba_stun(S), S > 0 -> Result = illegal('Maru-Bot wheels are jammed')
    ; \+ hub_status(online) -> Result = illegal('Smart Hub is OFFLINE (Maru-Bot halted)')
    ; \+ roomba_at(R)       -> Result = illegal('Maru-Bot is not in target room')
    ; \+ item_at(Item, R)   -> Result = illegal('Target snack was already taken by Gugu!')
    ; \+ room_scanned(R)    -> Result = illegal('Room scan lock lost (needs Kumo-Cam)')
    ; Result = valid
    ).

validate_pddl_action(contain_gugu(_, R), Result) :- !,
    ( roomba_stun(S), S > 0 -> Result = illegal('Maru-Bot wheels are jammed')
    ; \+ hub_status(online) -> Result = illegal('Smart Hub is OFFLINE (Maru-Bot halted)')
    ; \+ roomba_at(R)       -> Result = illegal('Maru-Bot is not in target room')
    ; \+ gugu_at(R)        -> Result = illegal('Gugu already fled the room!')
    ; gugu_hidden(true)    -> Result = illegal('Gugu is hidden in a celadon teacup cover!')
    ; \+ room_scanned(R)    -> Result = illegal('Room scan lock lost (needs Kumo-Cam)')
    ; Result = valid
    ).

validate_pddl_action(reboot_hub(_, R), Result) :- !,
    ( drone_stun(S), S > 0  -> Result = illegal('Kumo-Cam Drone is blinded')
    ; \+ drone_at(R)        -> Result = illegal('Kumo-Cam is not at Hallway')
    ; R \== hallway         -> Result = illegal('Smart Hub is only in Hallway')
    ; \+ hub_status(offline)-> Result = illegal('Smart Hub is already online')
    ; Result = valid
    ).

validate_pddl_action(Unknown, illegal(Msg)) :-
    format(atom(Msg), 'Unrecognized PDDL action: ~w', [Unknown]).

/* Apply validated PDDL action to Prolog KB */
apply_pddl_action(fly_drone(_, From, To), Msg) :- !,
    retractall(drone_at(_)), assertz(drone_at(To)),
    format(atom(Msg), '[Kumo-Cam] Hovered smoothly from ~w to ~w.', [From, To]).

apply_pddl_action(move_roomba_free(_, From, To), Msg) :- !,
    retractall(roomba_at(_)), assertz(roomba_at(To)),
    format(atom(Msg), '[Maru-Bot] Rolled across the floor from ~w to ~w.', [From, To]).

apply_pddl_action(move_roomba_gated(_, From, To), Msg) :- !,
    retractall(roomba_at(_)), assertz(roomba_at(To)),
    format(atom(Msg), '[Maru-Bot] Glided through the open smart gate from ~w to ~w.', [From, To]).

apply_pddl_action(open_gate(_, R1, R2), Msg) :- !,
    set_gate_state(R1, R2, open),
    format(atom(Msg), '[Kumo-Cam] BEEP! Remotely OPENED the smart pet-gate (~w <-> ~w) for Maru-Bot!', [R1, R2]).

apply_pddl_action(close_gate(_, R1, R2), Msg) :- !,
    set_gate_state(R1, R2, closed),
    adjust_alert(10),
    format(atom(Msg), '[Kumo-Cam] BEEP-LOCK! Remotely CLOSED smart pet-gate (~w <-> ~w) to cut off Gugu''s escape!', [R1, R2]).

apply_pddl_action(scan_room(_, R), Msg) :- !,
    ( room_scanned(R) -> true ; assertz(room_scanned(R)) ),
    adjust_alert(15),
    format(atom(Msg), '[Kumo-Cam] Swept a glowing cyan scan cone over ~w! Target coordinates locked for Maru-Bot.', [R]).

apply_pddl_action(vacuum_item(_, Item, R), Msg) :- !,
    retractall(item_at(Item, R)),
    item_spec(Item, Name, _, _, _),
    format(atom(Msg), '[Maru-Bot] WHOOSH! Vacuumed ~w right off ~w!', [Name, R]),
    retractall(game_status(_)),
    format(atom(LoseMsg), 'DEFEAT (Snack Vacuumed)! Maru-Bot vacuumed the ~w in ~w before Gugu could save it.', [Name, R]),
    assertz(game_status(lost(LoseMsg))).

apply_pddl_action(contain_gugu(_, R), Msg) :- !,
    format(atom(Msg), '[Maru-Bot] BOOP! Gently scooped Gugu into the Humane Pet Catch-Box in ~w!', [R]),
    retractall(game_status(_)),
    format(atom(LoseMsg), 'DEFEAT (Gently Caught)! Guided by Kumo-Cam''s scan lock, Maru-Bot scooped Gugu into the Catch-Box in ~w.', [R]),
    assertz(game_status(lost(LoseMsg))).

apply_pddl_action(reboot_hub(_, hallway), Msg) :- !,
    retractall(hub_status(_)), assertz(hub_status(online)),
    Msg = '[Kumo-Cam] Reached the Hallway breaker and REBOOTED the HomeOS Smart Hub back online!'.

/* ============================================================================
 * 8. DYNAMIC PDDL PROBLEM GENERATOR & CROSS-PLATFORM PYPERPLAN RUNNER
 * ============================================================================ */

pddl_path(FileName, FullPath) :-
    game_dir(Dir),
    atomic_list_concat([Dir, '/', FileName], FullPath).

write_problem_pddl(FilePath, Goals) :-
    setup_call_cleanup(
        open(FilePath, write, Out, [encoding(utf8)]),
        write_problem_stream(Out, Goals),
        close(Out)
    ).

write_problem_stream(Out, Goals) :-
    format(Out, '(define (problem gugu_penguin_state)~n', []),
    format(Out, '    (:domain homeos_adversaries)~n~n', []),
    format(Out, '    (:objects~n', []),
    format(Out, '        tatami_floor hallway study_floor living_floor kitchen_floor~n', []),
    format(Out, '        study_shelf sofa_top counter_top - room~n', []),
    format(Out, '        dried_fish potato_chips - item~n', []),
    format(Out, '        kumo_cam - drone~n', []),
    format(Out, '        maru_bot - roomba~n', []),
    format(Out, '    )~n~n', []),
    format(Out, '    (:init~n', []),

    /* Static topology links */
    forall(floor_link(A, B), format(Out, '        (floor_link ~w ~w)~n', [A, B])),
    forall(gate_link(A, B),  format(Out, '        (gate_link ~w ~w)~n', [A, B])),
    forall(air_link(A, B),   format(Out, '        (air_link ~w ~w)~n', [A, B])),

    /* Dynamic gate states */
    forall(gate_link(A, B), (
        ( is_gate_open(A, B)
        -> format(Out, '        (gate_open ~w ~w)~n', [A, B])
        ;  format(Out, '        (gate_closed ~w ~w)~n', [A, B])
        ),
        ( \+ is_gate_jammed(A, B)
        -> format(Out, '        (gate_ok ~w ~w)~n', [A, B])
        ;  true
        )
    )),

    /* Dynamic agent positions & stun readiness */
    drone_at(DPos),  format(Out, '        (at_drone kumo_cam ~w)~n', [DPos]),
    roomba_at(RPos), format(Out, '        (at_roomba maru_bot ~w)~n', [RPos]),
    ( drone_stun(0)  -> format(Out, '        (drone_ready kumo_cam)~n', []) ; true ),
    ( roomba_stun(0) -> format(Out, '        (roomba_ready maru_bot)~n', []) ; true ),

    /* Room scan status (complementary positive predicates) */
    forall((room_layer(R, L), L \== nest), (
        ( room_scanned(R)
        -> format(Out, '        (room_scanned ~w)~n', [R])
        ;  format(Out, '        (room_unscanned ~w)~n', [R])
        )
    )),

    /* Hub power status */
    format(Out, '        (hub_at hallway)~n', []),
    ( hub_status(online)
    -> format(Out, '        (hub_online)~n', [])
    ;  format(Out, '        (hub_offline)~n', [])
    ),

    /* Floor supplies */
    forall((item_at(I, R), (I == dried_fish ; I == potato_chips)),
           format(Out, '        (item_at ~w ~w)~n', [I, R])),

    /* Mouse snapshot if visible on a floor room */
    gugu_at(MPos),
    ( (room_layer(MPos, floor), gugu_hidden(false))
    -> format(Out, '        (gugu_at ~w)~n', [MPos])
    ;  true
    ),
    format(Out, '        (gugu_free)~n', []),
    format(Out, '    )~n~n', []),

    /* Dynamic Goal block */
    format(Out, '    (:goal~n        (and~n', []),
    forall(member(G, Goals), write_goal_term(Out, G)),
    format(Out, '        )~n    )~n)~n', []).

write_goal_term(Out, item_swept(I)) :- !,
    format(Out, '            (item_swept ~w)~n', [I]).
write_goal_term(Out, gugu_contained) :- !,
    format(Out, '            (gugu_contained)~n', []).
write_goal_term(Out, gate_closed(A, B)) :- !,
    format(Out, '            (gate_closed ~w ~w)~n', [A, B]).

/* Cross-platform Pyperplan invocation (auto-detects PATH / python -m pyperplan) */
run_planner_safe(ProblemFile, Result) :-
    pddl_path('adversary_domain.pddl', DomainFile),
    atom_concat(ProblemFile, '.soln', SolnFile),
    /* Crucial: remove stale .soln so unsolvable problems never reuse old plans */
    ( exists_file(SolnFile) -> catch(delete_file(SolnFile), _, true) ; true ),
    ( find_pyperplan_cmd(Exe, PrefixArgs)
    -> append(PrefixArgs, ['-s', 'astar', '-H', 'hff', DomainFile, ProblemFile], Args),
       catch(
           ( setup_call_cleanup(
                 process_create(Exe, Args, [stdout(null), stderr(pipe(Err)), process(PID)]),
                 read_string(Err, _, _Stderr),
                 close(Err)
             ),
             process_wait(PID, exit(_Status)),
             ( exists_file(SolnFile)
             -> read_soln_actions(SolnFile, Actions),
                ( Actions \= [] -> Result = plan(Actions) ; Result = no_solution )
             ;  Result = no_solution
             )
           ),
           _,
           Result = no_solution
       )
    ;  Result = no_solution
    ).

find_pyperplan_cmd(Exe, []) :-
    pyperplan_override(Exe), exists_file(Exe), !.
find_pyperplan_cmd(Exe, []) :-
    absolute_file_name(path(pyperplan), Exe, [access(execute), file_errors(fail)]), !.
find_pyperplan_cmd(Exe, []) :-
    absolute_file_name(path('pyperplan.exe'), Exe, [access(execute), file_errors(fail)]), !.
find_pyperplan_cmd(Exe, ['-m', 'pyperplan']) :-
    absolute_file_name(path(python3), Exe, [access(execute), file_errors(fail)]), !.
find_pyperplan_cmd(Exe, ['-m', 'pyperplan']) :-
    absolute_file_name(path(python), Exe, [access(execute), file_errors(fail)]), !.

read_soln_actions(SolnFile, Actions) :-
    setup_call_cleanup(
        open(SolnFile, read, In, [encoding(utf8)]),
        read_string(In, _, Content),
        close(In)
    ),
    split_string(Content, "\n", "\r", Lines0),
    include(line_has_paren, Lines0, Lines),
    maplist(parse_soln_line, Lines, Actions).

line_has_paren(Line) :- sub_string(Line, _, _, _, "(").

parse_soln_line(Line, Term) :-
    ( re_matchsub("\\(([^\\)]+)\\)", Line, Dict, [])
    -> Str = Dict.1,
       string_lower(Str, Low),
       split_string(Low, " ", " \t", Parts0),
       exclude(=(""), Parts0, Parts),
       maplist(atom_string, Atoms, Parts),
       Atoms = [Name | Args],
       Term =.. [Name | Args]
    ;  atom_string(Term, Line)
    ).

/* ============================================================================
 * 9. STATE HELPERS & ASCII 2.5D CLI VISUALIZATION
 * ============================================================================ */

set_plan(Actions) :-
    retractall(current_plan(_)),
    assertz(current_plan(Actions)).

set_player_msg(Msg) :-
    retractall(last_player_msg(_)),
    assertz(last_player_msg(Msg)).

log_event(Msg) :-
    ( event_log(Old) -> true ; Old = [] ),
    append(Old, [Msg], New),
    retractall(event_log(_)),
    assertz(event_log(New)).

set_ai_trace(Phase, GoalDesc, Status, LastAct, RemainingPlan) :-
    retractall(last_ai_trace(_)),
    assertz(last_ai_trace(trace(Phase, GoalDesc, Status, LastAct, RemainingPlan))).

render_cli_screen :-
    nl,
    draw_ascii_map,
    print_hud,
    print_room_details,
    print_turn_messages,
    ( debug_mode(true) -> print_ai_debug_trace ; true ),
    print_game_status_banner, !.

draw_ascii_map :-
    node_badge(study_shelf,   B_SS),
    node_badge(sofa_top,      B_ST),
    node_badge(counter_top,   B_CT),
    node_badge(study_floor,   B_SF),
    node_badge(living_floor,  B_LF),
    node_badge(kitchen_floor, B_KF),
    node_badge(hallway,       B_HW),
    node_badge(tatami_floor,  B_TF),
    node_badge(gugu_den,  B_MB),
    gate_badge(living_floor, tatami_floor,  G1B),
    gate_badge(living_floor, kitchen_floor, G2B),
    ( hub_status(online) -> HubB = 'HUB:ON ' ; HubB = 'HUB:OFF' ),
    write('================ SUNLIT TATAMI HOUSE (2.5D MAP) ================'), nl,
    format(' [HIGH]  [Shelf ~w]=====[Sofa  ~w]=====[Countr~w]~n', [B_SS, B_ST, B_CT]),
    write('              |                 |                 |'), nl,
    format(' [FLOOR] [Study ~w]-----[Livng ~w]==~w==[Kitcn ~w]~n', [B_SF, B_LF, G2B, B_KF]),
    format('              |                ~w                 : (duct <=150g)~n', [G1B]),
    format('         [Hallw ~w]-----[Tatmi ~w]................+~n', [B_HW, B_TF]),
    format('          (~w)            |~n', [HubB]),
    format(' [NEST]                    [Den   ~w]  (Safe Home Base)~n', [B_MB]),
    write(' Legend: G=Gugu  D=Kumo-Cam  R=Maru-Bot  *=Scanned  $=Snack'), nl,
    write('================================================================'), nl.

node_badge(Room, Badge) :-
    ( gugu_at(Room)  -> C1 = 'G' ; C1 = '.' ),
    ( drone_at(Room)  -> C2 = 'D' ; C2 = '.' ),
    ( roomba_at(Room) -> C3 = 'R' ; C3 = '.' ),
    ( room_scanned(Room) -> C4 = '*' ; C4 = '.' ),
    ( (item_at(dried_fish, Room) ; item_at(potato_chips, Room)) -> C5 = '$' ; C5 = '.' ),
    atomic_list_concat([C1, C2, C3, C4, C5], Badge).

gate_badge(A, B, 'X-JAM') :- is_gate_jammed(A, B), !.
gate_badge(A, B, ' OPEN') :- is_gate_open(A, B), !.
gate_badge(_, _, 'CLSD ').

print_hud :-
    turn_number(TN), turns_left(TL), stamina(St), max_stamina(MaxS),
    current_carry_weight(W), max_carry_weight(MaxW), alert_level(Al),
    delivered_items(Del), ai_phase(Phase),
    format(' Turn: ~w | Homeowner in: ~w turns | Stamina: ~w/~w | Carry: ~w/~wg | Alert: ~w%~n',
           [TN, TL, St, MaxS, W, MaxW, Al]),
    format(' Delivered to Den: ~w | HomeOS Mode: ~w~n', [Del, Phase]).

print_room_details :-
    gugu_at(Here),
    room_info(Here, Title, Desc),
    format('~n Location: ~w (~w)~n', [Title, Here]),
    format(' ~w~n', [Desc]),
    findall(I, item_at(I, Here), ItemsHere),
    ( ItemsHere \= []
    -> format(' Items here: ~w~n', [ItemsHere])
    ;  write(' Items here: none'), nl
    ),
    findall(Dir-To, player_edge(Here, Dir, To, _), Exits),
    format(' Exits: ~w~n', [Exits]).

print_turn_messages :-
    nl,
    last_player_msg(PM),
    format(' > ~w~n', [PM]),
    event_log(Events),
    forall(member(Ev, Events), format('   ~w~n', [Ev])).

print_ai_debug_trace :-
    last_ai_trace(trace(Phase, GoalDesc, Status, LastAct, RemPlan)),
    nl,
    write('--- [HomeOS PDDL Debug Trace] ----------------------------------'), nl,
    format(' Phase  : ~w (~w)~n', [Phase, GoalDesc]),
    format(' Status : ~w~n', [Status]),
    format(' Action : ~w~n', [LastAct]),
    format(' Queue  : ~w~n', [RemPlan]),
    write('----------------------------------------------------------------'), nl.

print_game_status_banner :-
    game_status(won(Msg)), !,
    nl, write('****************************************************************'), nl,
    format('  ~w~n', [Msg]),
    write('  Type start. to play again, or halt. to exit.'), nl,
    write('****************************************************************'), nl.
print_game_status_banner :-
    game_status(lost(Msg)), !,
    nl, write('################################################################'), nl,
    format('  ~w~n', [Msg]),
    write('  Type start. to try again, or halt. to exit.'), nl,
    write('################################################################'), nl.
print_game_status_banner.

print_inventory :-
    inventory(Inv),
    current_carry_weight(W),
    max_carry_weight(MaxW),
    max_climb_weight(MaxC),
    nl,
    format('=== Gugu''s Pouch (~w/~wg | Climb/Duct limit: <= ~wg) ===~n', [W, MaxW, MaxC]),
    ( Inv == []
    -> write('  (Empty)'), nl
    ;  forall(member(item(Id, IW, Cat), Inv), (
           item_spec(Id, Name, IW, Cat, Desc),
           format('  - ~w (~w, ~wg, ~w): ~w~n', [Id, Name, IW, Cat, Desc])
       ))
    ),
    write('Crafting recipes (use craft(Gadget).):'), nl,
    write('  * flash_decoy  = foil_scrap + rubber_band'), nl,
    write('  * wheel_jammer = cotton_tuft + paperclip'), nl,
    write('  * switch_hook  = paperclip + rubber_band'), nl, nl.
