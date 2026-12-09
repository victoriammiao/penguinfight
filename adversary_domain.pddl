(define (domain homeos_adversaries)
    (:requirements :strips :typing)

    (:types
        room item - object
        agent - object
        drone roomba - agent
    )

    (:predicates
        ;; Map topology
        (floor_link ?r1 ?r2 - room)
        (gate_link ?r1 ?r2 - room)
        (air_link ?r1 ?r2 - room)

        ;; Smart pet-gate states (complementary positive predicates for STRIPS)
        (gate_open ?r1 ?r2 - room)
        (gate_closed ?r1 ?r2 - room)
        (gate_ok ?r1 ?r2 - room)

        ;; Agent positions and readiness
        (at_drone ?d - drone ?r - room)
        (at_roomba ?b - roomba ?r - room)
        (drone_ready ?d - drone)
        (roomba_ready ?b - roomba)

        (hub_online)

        ;; Facts from Drone reports, never ground truth from unvisited rooms.
        (reported_food ?i - item ?r - room)
        (reported_gugu ?r - room)
        (surveyed ?r - room)
        (checked_penguin ?r - room)
        (item_swept ?i - item)
    )

    (:action fly_and_scan
        :parameters (?d - drone ?from ?to - room)
        :precondition (and
            (at_drone ?d ?from)
            (air_link ?from ?to)
            (hub_online)
            (drone_ready ?d)
        )
        :effect (and
            (not (at_drone ?d ?from))
            (at_drone ?d ?to)
            (surveyed ?to)
        )
    )

    ;; 2. Maru-Bot Roomba moves along an ungated floor corridor (requires Smart Hub)
    (:action move_roomba_free
        :parameters (?b - roomba ?from ?to - room)
        :precondition (and
            (at_roomba ?b ?from)
            (floor_link ?from ?to)
            (hub_online)
            (roomba_ready ?b)
        )
        :effect (and
            (not (at_roomba ?b ?from))
            (at_roomba ?b ?to)
        )
    )

    ;; 3. Maru-Bot Roomba moves through an OPEN smart pet-gate (requires Smart Hub)
    (:action move_roomba_gated
        :parameters (?b - roomba ?from ?to - room)
        :precondition (and
            (at_roomba ?b ?from)
            (gate_link ?from ?to)
            (gate_open ?from ?to)
            (hub_online)
            (roomba_ready ?b)
        )
        :effect (and
            (not (at_roomba ?b ?from))
            (at_roomba ?b ?to)
        )
    )

    ;; 4. Drone opens a closed smart pet-gate so Roomba can pass through
    (:action open_gate
        :parameters (?d - drone ?r1 ?r2 - room)
        :precondition (and
            (at_drone ?d ?r1)
            (gate_link ?r1 ?r2)
            (gate_closed ?r1 ?r2)
            (gate_ok ?r1 ?r2)
            (hub_online)
            (drone_ready ?d)
        )
        :effect (and
            (not (gate_closed ?r1 ?r2))
            (not (gate_closed ?r2 ?r1))
            (gate_open ?r1 ?r2)
            (gate_open ?r2 ?r1)
        )
    )

    (:action scan_room
        :parameters (?d - drone ?r - room)
        :precondition (and (at_drone ?d ?r) (hub_online) (drone_ready ?d))
        :effect (surveyed ?r)
    )

    (:action vacuum_item
        :parameters (?b - roomba ?i - item ?r - room)
        :precondition (and
            (at_roomba ?b ?r)
            (reported_food ?i ?r)
            (hub_online)
            (roomba_ready ?b)
        )
        :effect (and (not (reported_food ?i ?r)) (item_swept ?i))
    )

    (:action check_penguin
        :parameters (?b - roomba ?r - room)
        :precondition (and
            (at_roomba ?b ?r)
            (reported_gugu ?r)
            (hub_online)
            (roomba_ready ?b)
        )
        :effect (checked_penguin ?r)
    )
)
