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

        ;; Room scan status (Drone must scan before Roomba can vacuum or contain)
        (room_scanned ?r - room)
        (room_unscanned ?r - room)

        ;; Smart hub power status (needed for Drone to open/close smart gates)
        (hub_at ?r - room)
        (hub_online)
        (hub_offline)

        ;; Target snacks & Gugu Penguin snapshot
        (item_at ?i - item ?r - room)
        (item_swept ?i - item)
        (gugu_at ?r - room)
        (gugu_free)
        (gugu_contained)
    )

    ;; 1. Kumo-Cam Drone flies between connected air zones (floor and high shelves)
    (:action fly_drone
        :parameters (?d - drone ?from ?to - room)
        :precondition (and
            (at_drone ?d ?from)
            (air_link ?from ?to)
            (drone_ready ?d)
        )
        :effect (and
            (not (at_drone ?d ?from))
            (at_drone ?d ?to)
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

    ;; 5. Drone closes an open smart pet-gate to cut off Gugu's escape route
    (:action close_gate
        :parameters (?d - drone ?r1 ?r2 - room)
        :precondition (and
            (at_drone ?d ?r1)
            (gate_link ?r1 ?r2)
            (gate_open ?r1 ?r2)
            (gate_ok ?r1 ?r2)
            (hub_online)
            (drone_ready ?d)
        )
        :effect (and
            (not (gate_open ?r1 ?r2))
            (not (gate_open ?r2 ?r1))
            (gate_closed ?r1 ?r2)
            (gate_closed ?r2 ?r1)
        )
    )

    ;; 6. Drone scans a room to provide target lock for Roomba (requires Smart Hub)
    (:action scan_room
        :parameters (?d - drone ?r - room)
        :precondition (and
            (at_drone ?d ?r)
            (room_unscanned ?r)
            (hub_online)
            (drone_ready ?d)
        )
        :effect (and
            (not (room_unscanned ?r))
            (room_scanned ?r)
        )
    )

    ;; 7. Roomba vacuums a target snack in a Drone-scanned room (requires Smart Hub)
    (:action vacuum_item
        :parameters (?b - roomba ?i - item ?r - room)
        :precondition (and
            (at_roomba ?b ?r)
            (item_at ?i ?r)
            (room_scanned ?r)
            (hub_online)
            (roomba_ready ?b)
        )
        :effect (and
            (not (item_at ?i ?r))
            (item_swept ?i)
        )
    )

    ;; 8. Roomba gently scoops Gugu into the humane catch-box (requires Smart Hub)
    (:action contain_gugu
        :parameters (?b - roomba ?r - room)
        :precondition (and
            (at_roomba ?b ?r)
            (gugu_at ?r)
            (gugu_free)
            (room_scanned ?r)
            (hub_online)
            (roomba_ready ?b)
        )
        :effect (and
            (not (gugu_free))
            (gugu_contained)
        )
    )

    ;; 9. Drone reboots the Smart Hub after Gugu trips the hallway breaker
    (:action reboot_hub
        :parameters (?d - drone ?r - room)
        :precondition (and
            (at_drone ?d ?r)
            (hub_at ?r)
            (hub_offline)
            (drone_ready ?d)
        )
        :effect (and
            (not (hub_offline))
            (hub_online)
        )
    )
)
