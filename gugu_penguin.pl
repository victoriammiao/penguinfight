/* ============================================================================
 * Gugu Penguin: HomeOS Heist
 * A Japanese Sunlit 2.5D Micro-World Text & Visual Adventure in SWI-Prolog
 * with Collaborative STRIPS PDDL Adversaries (Pyperplan)
 *
 * Usage:
 *   ?- [gugu_penguin].
 *   ?- start.       % Start the terminal game and open its 3D Web UI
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
    last_survey/2,
    reported_gugu/1,
    drone_has_spotted_gugu/0,
    reported_food/2,
    next_enemy/1,
    pursuit_plan/2,
    roomba_cargo/1,
    food_safe_through/2,
    stamina_safe_through/1,
    roomba_contact/0,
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
    'Stops Kumo-Cam for 2 turns, resets Alert to 0, and releases Maru-Bot''s stored snacks. (10g)').
item_spec(wheel_jammer,    'Wheel & Gate Jammer', 20, gadget,
    'Jams Maru-Bot for 2 full turns (if nearby), or wedges an adjacent smart gate. On use, releases stored snacks. (20g)').
item_spec(switch_hook,     'Breaker Switch Hook', 15, gadget,
    'Permanently shuts down both robots at the hallway breaker, or toggles an adjacent gate. On use, releases stored snacks. (15g)').

/* Crafting recipes: recipe(ResultGadget, IngredientList) */
recipe(flash_decoy,  [foil_scrap, rubber_band]).
recipe(wheel_jammer, [cotton_tuft, paperclip]).
recipe(switch_hook,  [paperclip, rubber_band]).

material_spawn(paperclip, tatami_floor).
material_spawn(rubber_band, hallway).
material_spawn(cotton_tuft, sofa_top).
material_spawn(foil_scrap, counter_top).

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
    retractall(last_survey(_, _)),
    retractall(reported_gugu(_)),
    retractall(drone_has_spotted_gugu),
    retractall(reported_food(_, _)),
    retractall(next_enemy(_)), assertz(next_enemy(drone)),
    retractall(pursuit_plan(_, _)),
    retractall(roomba_cargo(_)),
    retractall(food_safe_through(_, _)),
    retractall(stamina_safe_through(_)),
    retractall(roomba_contact),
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
    forall(material_spawn(Material, Room), assertz(item_at(Material, Room))),

    assertz(inventory([])),
    assertz(delivered_items([])),
    max_stamina(MaxS), assertz(stamina(MaxS)),
    initial_turns(T0), assertz(turns_left(T0)),
    assertz(turn_number(0)),
    assertz(alert_level(0)),
    assertz(gugu_hidden(false)),
    assertz(game_status(playing)),
    assertz(ai_phase(search)),
    assertz(current_plan([])),
    assertz(event_log([])),
    assertz(last_player_msg('Gugu peeks out of her cozy hideout. Time to gather dried fish & chips!')),

    /* Generate initial default problem & compute default PDDL joint plan */
    generate_default_plan_on_start.

generate_default_plan_on_start :-
    survey_goal(Room),
    pddl_path('adversary_problem.pddl', DefaultProb),
    write_problem_pddl(DefaultProb, [surveyed(Room)]),
    ( run_planner_safe(DefaultProb, plan(Actions))
    -> set_plan(Actions),
       set_ai_trace(search, 'Initial Drone survey', 'Ready', none, Actions)
    ;  set_ai_trace(search, 'Initial Drone survey', 'Local survey fallback', none, [])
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
    reset_game,
    (   current_predicate(gugu_web_ui:start_local_game/0)
    ->  catch(gugu_web_ui:start_local_game, Error, print_message(warning, Error))
    ;   true
    ).

reset_game :-
    with_mutex(gugu_game, (
        init_world,
        instructions,
        render_cli_screen
    )), !.

instructions :-
    nl,
    write('====================================================================='), nl,
    write('   GUGU PENGUIN: HOMEOS HEIST  (SWI-Prolog + PDDL STRIPS Edition)     '), nl,
    write('====================================================================='), nl,
    write('You are Gugu, a tiny clever penguin girl in a penguin hoodie in a sunlit Japanese house!'), nl,
    write('Goal (Win 1): Deliver BOTH dried_fish & potato_chips to den.'), nl,
    write('Goal (Win 2): Deliver dried_fish AND trip the Hallway Smart Hub!'), nl,
    write('Avoid losing all your stamina or running out of turns. Any used gadget releases Maru-Bot cargo.'), nl,
    nl,
    write('Available Prolog commands:'), nl,
    write('  start.               -- Start or restart the shared terminal and 3D game.'), nl,
    write('  n. s. e. w.          -- Move North / South / East / West.'), nl,
    write('  up.  down.           -- Climb to high furniture / descend to floor.'), nl,
    write('  take(Item).          -- Pick up an item (max carry 300g).'), nl,
    write('  drop(Item).          -- Drop item (auto-delivers supplies in den).'), nl,
    write('  deliver.             -- Deposit all carried supplies in den.'), nl,
    write('  inv.                 -- Inspect inventory list, weights & recipes.'), nl,
    write('  craft(Gadget).       -- Craft flash_decoy / wheel_jammer / switch_hook.'), nl,
    write('  use(Gadget).         -- Use a crafted gadget against HomeOS.'), nl,
    write('  hide.                -- Try hiding in a celadon teacup cover (random roll).'), nl,
    write('  rest.                -- Wait 1 turn (restores +6 stamina in den).'), nl,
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
    with_mutex(gugu_game, (
        execute_turn(Action, _Outcome),
        render_cli_screen
    )), !.

/* ============================================================================
 * 4. TURN ENGINE & PLAYER ACTIONS (LIST INVENTORY, ARITHMETIC, RANDOMNESS)
 * ============================================================================ */

execute_turn(_, game_over) :-
    game_status(Status), Status \= playing, !,
    set_player_msg('The game has already ended. Enter start. to play again!').

execute_turn(Action, Outcome) :-
    retractall(event_log(_)), assertz(event_log([])),
    ( perform_player_action(Action, ConsumesTurn, Msg)
    -> ( Action = use(Gadget), ConsumesTurn == true
       -> restore_gadget_materials(Gadget),
          release_roomba_cargo
       ;  true
       ),
       refresh_contact,
       set_player_msg(Msg),
       ( ConsumesTurn == true
       -> advance_turn_counters,
          check_win_conditions,
          check_exhaustion_or_stranded_food,
          ( game_status(playing)
          -> ai_turn,
             check_post_ai_conditions
          ;  true
          ),
          Outcome = ok
       ;  check_exhaustion_or_stranded_food,
          Outcome = no_turn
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

/* A spent gadget returns its materials to their original pickup spots. */
restore_gadget_materials(Gadget) :-
    recipe(Gadget, Ingredients),
    forall((member(Material, Ingredients), material_spawn(Material, Room)),
           assertz(item_at(Material, Room))).

/* --- Tactical Gadgets (Direct Counterplay Against PDDL Plan!) --- */
perform_player_action(use(flash_decoy), ConsumesTurn, Msg) :- !,
    inventory(Inv),
    ( select(item(flash_decoy, _, _), Inv, RestInv)
    -> retractall(inventory(_)), assertz(inventory(RestInv)),
       retractall(gugu_hidden(_)), assertz(gugu_hidden(false)),
       retractall(drone_stun(_)), assertz(drone_stun(2)),
       retractall(alert_level(_)), assertz(alert_level(0)),
       Msg = 'FLASH! Alert reset to 0. Kumo-Cam is blinded for 2 turns!',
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
          forall((canonical_gate_pair(GA, GB), \+ is_gate_jammed(GA, GB)),
                 set_gate_state(GA, GB, open)),
          adjust_alert(-15),
          Msg = 'CLICK! Hallway Smart Hub is OFFLINE! Both robots are permanently stopped. Unjammed gates opened!',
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

/* --- Win, exhaustion, and snack recovery --- */
check_win_conditions :-
    game_status(playing),
    delivered_items(Del),
    memberchk(dried_fish, Del),
    memberchk(potato_chips, Del), !,
    retractall(game_status(_)),
    assertz(game_status(won('VICTORY! Gugu delivered both snacks to the Den!'))).
check_win_conditions.

check_exhaustion_or_stranded_food :-
    game_status(playing), !,
    ( stamina(0)
    -> lose_game('DEFEAT (Exhausted)! Gugu ran out of stamina.')
    ;  roomba_cargo(_), \+ snack_rescue_possible
    -> lose_game('DEFEAT (Snacks Trapped)! No usable gadget can be obtained to recover the snacks.')
    ;  true
    ).
check_exhaustion_or_stranded_food.

check_post_ai_conditions :-
    check_exhaustion_or_stranded_food,
    ( game_status(playing), turns_left(TL), TL =< 0
    -> lose_game('DEFEAT (Time Up)! The homeowner returned before both snacks were delivered.')
    ;  true
    ).

lose_game(Msg) :-
    retractall(game_status(_)),
    assertz(game_status(lost(Msg))).

/* Use an optimistic map: Gugu can drop weight and an unjammed gate may
   open. Declare defeat only if even this map offers no rescue. */
snack_rescue_possible :-
    gugu_at(Here),
    reachable_rooms(rescue_link, [Here], [], Reachable),
    ( carrying_item(Gadget), item_spec(Gadget, _, _, gadget, _)
    ; item_spec(Gadget, _, _, gadget, _), item_at(Gadget, R), memberchk(R, Reachable)
    ; recipe(Gadget, Ingredients), maplist(rescue_material_available(Reachable), Ingredients)
    ),
    rescue_gadget_usable(Gadget, Reachable), !.

rescue_material_available(Rooms, Item) :-
    ( carrying_item(Item)
    ; item_at(Item, Room), memberchk(Room, Rooms)
    ).

rescue_gadget_usable(flash_decoy, _).
rescue_gadget_usable(switch_hook, Rooms) :-
    ( hub_status(online), memberchk(hallway, Rooms)
    ; member(Room, Rooms), gate_link(Room, Other), \+ is_gate_jammed(Room, Other)
    ).
rescue_gadget_usable(wheel_jammer, Rooms) :-
    ( member(Room, Rooms), roomba_near(Room)
    ; member(Room, Rooms), gate_link(Room, Other), \+ is_gate_jammed(Room, Other)
    ; hub_status(online), roomba_at(From),
      reachable_rooms(roomba_route_link, [From], [], BotRooms),
      member(BotRoom, BotRooms), member(Room, Rooms), roomba_near_position(Room, BotRoom)
    ).

rescue_link(From, To) :-
    player_edge(From, _, To, Kind),
    ( Kind \== gate ; is_gate_open(From, To) ; \+ is_gate_jammed(From, To) ).

reachable_rooms(_, [], Seen, Seen).
reachable_rooms(Link, [Room|Queue], Seen, Rooms) :-
    ( memberchk(Room, Seen)
    -> reachable_rooms(Link, Queue, Seen, Rooms)
    ;  findall(Next, call(Link, Room, Next), Neighbors),
       append(Queue, Neighbors, Pending),
       reachable_rooms(Link, Pending, [Room|Seen], Rooms)
    ).

release_roomba_cargo :-
    findall(Item, retract(roomba_cargo(Item)), Items),
    ( Items == []
    -> true
    ;  roomba_at(Room),
       turn_number(BeforeUse),
       SafeThrough is BeforeUse + 6,
       forall(member(Item, Items), (
           assertz(item_at(Item, Room)),
           retractall(reported_food(Item, _)),
           retractall(food_safe_through(Item, _)),
           assertz(food_safe_through(Item, SafeThrough))
       )),
       format(atom(Msg), '[Maru-Bot] Dropped ~w in ~w. Safe from vacuuming for the next 5 turns.', [Items, Room]),
       log_event(Msg)
    ).

food_protected(Item) :-
    food_safe_through(Item, Until),
    turn_number(Turn),
    Turn =< Until.

apply_collision_damage(Msg) :-
    turn_number(Turn),
    ( stamina_safe_through(Until), Turn =< Until
    -> Msg = 'Protected from collisions.'
    ;  take_enemy_damage,
       Msg = '-4 stamina. Protected from collisions for the next 2 turns.'
    ).

take_enemy_damage :-
    adjust_stamina(-4),
    turn_number(Turn),
    SafeThrough is Turn + 2,
    retractall(stamina_safe_through(_)),
    assertz(stamina_safe_through(SafeThrough)).

drone_sighting_alert(15) :-
    drone_has_spotted_gugu, !.
drone_sighting_alert(10) :-
    assertz(drone_has_spotted_gugu).

refresh_contact :-
    ( roomba_at(Room), gugu_at(Room)
    -> true
    ;  retractall(roomba_contact)
    ).

/* --- HomeOS uses observed targets only. Each player turn grants one
       enemy action. A Drone flight includes the scan on arrival. --- */
ai_turn :-
    ( hub_status(offline)
    -> retractall(pursuit_plan(_, _)),
       set_plan([]),
       record_ai(offline, 'Smart Hub shut down', 'Both robots stopped', idle, [])
    ;  ( reported_target(Target), next_enemy(vacuum)
       -> set_next_enemy(drone),
          vacuum_turn(Target)
       ;  drone_turn,
          ( reported_target(_) -> set_next_enemy(vacuum) ; set_next_enemy(drone) )
       ),
       tick_stun_timers
    ).

set_next_enemy(Actor) :-
    retractall(next_enemy(_)),
    assertz(next_enemy(Actor)).

tick_stun_timers :-
    drone_stun(DS),
    ( DS > 0 -> D1 is DS - 1, retractall(drone_stun(_)), assertz(drone_stun(D1)) ; true ),
    roomba_stun(RS),
    ( RS > 0 -> R1 is RS - 1, retractall(roomba_stun(_)), assertz(roomba_stun(R1)) ; true ).

reported_target(penguin(Room)) :-
    reported_gugu(Room), !.
reported_target(snack(Item, Room)) :-
    roomba_at(From),
    findall(Distance-Id-Place, (
        reported_food(Id, Place),
        route_to(roomba_route_link, From, Place, Route),
        length(Route, Distance)
    ), Options),
    sort(Options, [_-Item-Room|_]).

roomba_passable_neighbor(From, To) :- floor_link(From, To).
roomba_passable_neighbor(From, To) :- gate_link(From, To), is_gate_open(From, To).
roomba_near(Room) :-
    roomba_at(BotRoom),
    roomba_near_position(Room, BotRoom).

roomba_near_position(Room, BotRoom) :-
    ( Room == BotRoom ; floor_link(Room, BotRoom) ; gate_link(Room, BotRoom) ).

roomba_route_link(From, To) :- roomba_passable_neighbor(From, To).
roomba_route_link(From, To) :-
    gate_link(From, To), is_gate_closed(From, To), \+ is_gate_jammed(From, To).

route_to(Link, From, To, Route) :-
    shortest_route(Link, [From-[]], [], To, Reverse),
    reverse(Reverse, Route).

shortest_route(_, [To-Path|_], _, To, Path) :- !.
shortest_route(Link, [Room-Path|Queue], Seen, To, Result) :-
    ( memberchk(Room, Seen)
    -> shortest_route(Link, Queue, Seen, To, Result)
    ;  findall(Next-[Next|Path], call(Link, Room, Next), Steps),
       append(Queue, Steps, Pending),
       shortest_route(Link, Pending, [Room|Seen], To, Result)
    ).

survey_goal(Room) :-
    drone_at(Here),
    findall(Last-Rank-Candidate, (
        ( Candidate = Here ; air_link(Here, Candidate) ),
        ( last_survey(Candidate, Last) -> true ; Last = -1 ),
        ( room_layer(Candidate, floor) -> Rank = 0 ; Rank = 1 )
    ), Options),
    sort(Options, [_-_-Room|_]).

drone_turn :-
    drone_stun(S), S > 0, !,
    record_ai(search, 'Drone survey', 'Drone blinded', wait(drone), []).
drone_turn :-
    reported_target(Target),
    pursuit_plan(Target, [Action|Rest]),
    drone_action(Action),
    validate_pddl_action(Action, valid), !,
    execute_pursuit_action(Target, Action, Rest, 'Drone assists the joint plan').
drone_turn :-
    reported_gugu(Room),
    Target = penguin(Room),
    fallback_vacuum_action(Target, Action),
    drone_action(Action), !,
    execute_pursuit_action(Target, Action, [], 'Drone clears the route to the last sighting').
drone_turn :-
    reported_gugu(Room), !,
    ( plan_goal(surveyed(Room), Action, _, valid), survey_action(_, Action)
    -> Status = 'Tracking last sighting'
    ;  drone_survey_step(Room, Action),
       Status = 'Local search toward last sighting'
    ),
    apply_pddl_action(Action, Msg),
    log_event(Msg),
    ( reported_gugu(Seen)
    -> Target = penguin(Seen),
       ( pursuit_plan(Target, Rest) -> true ; clear_pursuit_plan, Rest = [] ),
       pursuit_trace(Target, Status, Action, Rest)
    ;  clear_pursuit_plan,
       record_ai(search, 'Gugu was not at the last reported location', Status, Action, [])
    ).
drone_turn :-
    survey_goal(Room),
    ( turn_number(1), current_plan([Action]), survey_action(Room, Action),
      validate_pddl_action(Action, valid)
    -> Status = 'Executed default plan'
    ;  plan_goal(surveyed(Room), Action, [], valid)
    -> Status = 'Planned survey'
    ;  drone_survey_step(Room, Action),
       Status = 'Local survey fallback'
    ),
    apply_pddl_action(Action, Msg),
    log_event(Msg),
    set_plan([]),
    ( reported_gugu(Seen)
    -> pursuit_trace(penguin(Seen), Status, Action, [])
    ;  record_ai(search, 'Drone searches and reports observations', Status, Action, [])
    ).

drone_survey_step(Room, Action) :-
    drone_at(Here),
    route_to(air_link, Here, Room, Route),
    ( Route = [] -> Action = scan_room(kumo_cam, Room)
    ; Route = [Next|_], Action = fly_and_scan(kumo_cam, Here, Next)
    ),
    validate_pddl_action(Action, valid).

survey_action(Room, scan_room(_, Room)).
survey_action(Room, fly_and_scan(_, _, Room)).
drone_action(Action) :- survey_action(_, Action).
drone_action(open_gate(_, _, _)).

vacuum_turn(Target) :-
    roomba_stun(S), S > 0, !,
    pursuit_trace(Target, 'Maru-Bot wheels jammed', wait(vacuum), []).
vacuum_turn(Target) :-
    ( pursuit_plan(Target, [Cached|Queued]), next_pursuit_step_valid(Cached)
    -> Action = Cached, Rest = Queued, Status = 'Executed cached joint plan'
    ;  clear_pursuit_plan,
       target_goal(Target, Goal),
       plan_goal(Goal, Action, Rest, valid)
    -> Status = 'Replanned from latest reports'
    ;  fallback_vacuum_action(Target, Action)
    -> Rest = [], Status = 'Local route to reported target'
    ;  Action = wait(vacuum), Rest = [], Status = 'No reachable route to reported target'
    ),
    ( drone_action(Action)
    -> save_pursuit_plan(Target, [Action|Rest]),
       log_event('[Maru-Bot] Waiting for Kumo-Cam to clear the route.'),
       pursuit_trace(Target, 'Waiting for Drone route support', wait(vacuum), [Action|Rest])
    ;  Action = wait(vacuum)
    -> log_event('[Maru-Bot] Cannot reach the reported location.'),
       pursuit_trace(Target, Status, Action, [])
    ;  execute_pursuit_action(Target, Action, Rest, Status)
    ).

next_pursuit_step_valid(Action) :-
    ( drone_action(Action), drone_stun(S), S > 0
    -> true
    ;  validate_pddl_action(Action, valid)
    ).

target_goal(penguin(Room), checked_penguin(Room)).
target_goal(snack(Item, _), item_swept(Item)).

plan_goal(Goal, Action, Rest, Result) :-
    pddl_path('adversary_problem_live.pddl', Path),
    write_problem_pddl(Path, [Goal]),
    run_planner_safe(Path, plan([Action|Rest])),
    validate_pddl_action(Action, Result).

fallback_vacuum_action(Target, Action) :-
    target_room(Target, Room),
    roomba_at(From),
    ( route_to(roomba_passable_neighbor, From, Room, Route)
    -> true
    ;  route_to(roomba_route_link, From, Room, Route)
    ),
    ( Route = []
    -> ( Target = penguin(_) -> Action = check_penguin(maru_bot, Room)
       ; Target = snack(Item, _), Action = vacuum_item(maru_bot, Item, Room) )
    ;  Route = [Next|_],
       ( floor_link(From, Next) -> Action = move_roomba_free(maru_bot, From, Next)
       ; is_gate_open(From, Next) -> Action = move_roomba_gated(maru_bot, From, Next)
       ; drone_gate_support(From, Next, Action)
       )
    ),
    next_pursuit_step_valid(Action).

drone_gate_support(From, To, Action) :-
    drone_at(Here),
    ( Here == From -> Action = open_gate(kumo_cam, From, To)
    ; Here == To   -> Action = open_gate(kumo_cam, To, From)
    ; route_to(air_link, Here, From, [Next|_]),
      Action = fly_and_scan(kumo_cam, Here, Next)
    ).

target_room(penguin(Room), Room).
target_room(snack(_, Room), Room).

execute_pursuit_action(Target, Action, Rest, Status) :-
    save_pursuit_plan(Target, Rest),
    apply_pddl_action(Action, Msg),
    log_event(Msg),
    ( pursuit_plan(Target, Remaining) -> true ; Remaining = [] ),
    pursuit_trace(Target, Status, Action, Remaining).

save_pursuit_plan(Target, Actions) :-
    retractall(pursuit_plan(_, _)),
    assertz(pursuit_plan(Target, Actions)),
    set_plan(Actions).

clear_pursuit_plan :-
    retractall(pursuit_plan(_, _)),
    set_plan([]).

pursuit_trace(penguin(Room), Status, Action, Rest) :-
    format(atom(Goal), 'Pursue last reported Gugu sighting in ~w', [Room]),
    record_ai(pursuit, Goal, Status, Action, Rest).
pursuit_trace(snack(Item, Room), Status, Action, Rest) :-
    format(atom(Goal), 'Collect reported ~w in ~w', [Item, Room]),
    record_ai(collect, Goal, Status, Action, Rest).

record_ai(Phase, Goal, Status, Action, Rest) :-
    retractall(ai_phase(_)), assertz(ai_phase(Phase)),
    set_ai_trace(Phase, Goal, Status, Action, Rest).

/* ============================================================================
 * 7. PDDL ACTION VALIDATION AND EXECUTION
 * ============================================================================ */

validate_pddl_action(_, illegal('Smart Hub is OFFLINE')) :-
    hub_status(offline), !.

validate_pddl_action(fly_and_scan(_, From, To), Result) :- !,
    ( drone_stun(S), S > 0 -> Result = illegal('Drone blinded')
    ; \+ drone_at(From)    -> Result = illegal('Drone is no longer at expected room')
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

validate_pddl_action(scan_room(_, R), Result) :- !,
    ( drone_stun(S), S > 0 -> Result = illegal('Drone blinded')
    ; \+ drone_at(R)       -> Result = illegal('Drone is not in target room')
    ; Result = valid
    ).

validate_pddl_action(vacuum_item(_, Item, Room), Result) :- !,
    validate_vacuum_visit(snack(Item, Room), Room, Result).
validate_pddl_action(check_penguin(_, Room), Result) :- !,
    validate_vacuum_visit(penguin(Room), Room, Result).

validate_pddl_action(Unknown, illegal(Msg)) :-
    format(atom(Msg), 'Unrecognized PDDL action: ~w', [Unknown]).

/* Arrival permits a local check. An empty room invalidates the report;
   it never reveals where the target actually went. */
validate_vacuum_visit(Target, Room, Result) :-
    ( roomba_stun(S), S > 0  -> Result = illegal('Maru-Bot wheels jammed')
    ; \+ reported_target(Target) -> Result = illegal('Target report no longer active')
    ; \+ roomba_at(Room)     -> Result = illegal('Maru-Bot is not in target room')
    ; Result = valid
    ).

/* Apply validated PDDL action to Prolog KB */
apply_pddl_action(fly_and_scan(_, From, To), Msg) :- !,
    retractall(drone_at(_)), assertz(drone_at(To)),
    format(atom(Move), '[Kumo-Cam] Flew from ~w to ~w.', [From, To]),
    log_event(Move),
    scan_for_targets(To, Msg).

apply_pddl_action(move_roomba_free(_, From, To), Msg) :- !,
    move_roomba(From, To, Msg).
apply_pddl_action(move_roomba_gated(_, From, To), Msg) :- !,
    move_roomba(From, To, Msg).

apply_pddl_action(open_gate(_, R1, R2), Msg) :- !,
    set_gate_state(R1, R2, open),
    format(atom(Msg), '[Kumo-Cam] BEEP! Remotely OPENED the smart pet-gate (~w <-> ~w) for Maru-Bot!', [R1, R2]).

apply_pddl_action(scan_room(_, Room), Msg) :- !,
    scan_for_targets(Room, Msg).

apply_pddl_action(vacuum_item(_, Item, Room), Msg) :- !,
    retractall(reported_food(Item, Room)),
    clear_pursuit_plan,
    ( \+ food_protected(Item), retract(item_at(Item, Room))
    -> assertz(roomba_cargo(Item)),
       format(atom(Msg), '[Maru-Bot] Stored ~w from ~w. Use any gadget successfully to release it.', [Item, Room])
    ;  format(atom(Msg), '[Maru-Bot] ~w is no longer available in ~w. Report cleared.', [Item, Room])
    ),
    roomba_collision(Room).

apply_pddl_action(check_penguin(_, Room), Msg) :- !,
    ( visible_penguin(Room)
    -> roomba_collision(Room),
       format(atom(Msg), '[Maru-Bot] Reached Gugu in ~w.', [Room])
    ;  retractall(reported_gugu(Room)),
       clear_pursuit_plan,
       format(atom(Msg), '[Maru-Bot] No sign of Gugu in ~w. Report cleared.', [Room])
    ).

move_roomba(From, To, Msg) :-
    retractall(roomba_at(_)), assertz(roomba_at(To)),
    refresh_contact,
    format(atom(Msg), '[Maru-Bot] Rolled from ~w to ~w.', [From, To]),
    roomba_collision(To).

visible_penguin(Room) :-
    gugu_at(Room),
    gugu_hidden(false).

roomba_collision(Room) :-
    ( visible_penguin(Room), \+ roomba_contact
    -> assertz(roomba_contact),
       apply_collision_damage(Damage),
       format(atom(Msg), '[Maru-Bot] Collided with Gugu in ~w. ~w', [Room, Damage]),
       log_event(Msg)
    ;  true
    ).

scan_for_targets(Room, Msg) :-
    turn_number(Turn),
    retractall(last_survey(Room, _)),
    assertz(last_survey(Room, Turn)),
    ( visible_penguin(Room)
    -> retractall(reported_gugu(_)),
       assertz(reported_gugu(Room)),
       drone_sighting_alert(AlertGain),
       adjust_alert(AlertGain),
       take_enemy_damage,
       format(atom(Sight), '[Kumo-Cam] Spotted Gugu in ~w! Alert +~w. -4 stamina.', [Room, AlertGain]),
       log_event(Sight)
    ;  retract(reported_gugu(Room))
    -> format(atom(Lost), '[Kumo-Cam] Lost sight of Gugu in ~w. Report cleared.', [Room]),
       log_event(Lost)
    ;  true
    ),
    forall(item_spec(Item, _, _, supply, _), survey_food(Item, Room)),
    format(atom(Msg), '[Kumo-Cam] Surveyed ~w.', [Room]).

survey_food(Item, Room) :-
    ( item_at(Item, Room), \+ food_protected(Item)
    -> ( reported_food(Item, Room)
       -> true
       ;  retractall(reported_food(Item, _)),
          assertz(reported_food(Item, Room)),
          format(atom(Msg), '[Kumo-Cam] Reported ~w in ~w to Maru-Bot.', [Item, Room]),
          log_event(Msg)
       )
    ;  retract(reported_food(Item, Room))
    -> format(atom(Msg), '[Kumo-Cam] ~w no longer available in ~w. Report cleared.', [Item, Room]),
       log_event(Msg)
    ;  true
    ).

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

    /* Only share observed locations. A fresh survey goal models where
       to look, with observations resolved against the live world in Prolog. */
    ( hub_status(online) -> format(Out, '        (hub_online)~n', []) ; true ),
    forall(reported_food(I, R), format(Out, '        (reported_food ~w ~w)~n', [I, R])),
    forall(reported_gugu(R), format(Out, '        (reported_gugu ~w)~n', [R])),
    format(Out, '    )~n~n', []),

    /* Dynamic Goal block */
    format(Out, '    (:goal~n        (and~n', []),
    forall(member(G, Goals), write_goal_term(Out, G)),
    format(Out, '        )~n    )~n)~n', []).

write_goal_term(Out, item_swept(I)) :- !,
    format(Out, '            (item_swept ~w)~n', [I]).
write_goal_term(Out, checked_penguin(Room)) :- !,
    format(Out, '            (checked_penguin ~w)~n', [Room]).
write_goal_term(Out, surveyed(Room)) :- !,
    format(Out, '            (surveyed ~w)~n', [Room]).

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
                 process_create(Exe, Args, [stdin(null), stdout(null), stderr(pipe(Err)), process(PID)]),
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
    write(' Legend: G=Gugu  D=Kumo-Cam  R=Maru-Bot  !=Reported target  $=Snack'), nl,
    write('================================================================'), nl.

node_badge(Room, Badge) :-
    ( gugu_at(Room)  -> C1 = 'G' ; C1 = '.' ),
    ( drone_at(Room)  -> C2 = 'D' ; C2 = '.' ),
    ( roomba_at(Room) -> C3 = 'R' ; C3 = '.' ),
    ( (reported_gugu(Room); reported_food(_, Room)) -> C4 = '!' ; C4 = '.' ),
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
    findall(Item, roomba_cargo(Item), Cargo),
    format(' Delivered to Den: ~w | Maru-Bot cargo: ~w | HomeOS Mode: ~w~n', [Del, Cargo, Phase]).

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
