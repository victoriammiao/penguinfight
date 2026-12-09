(define (problem gugu_penguin_state)
    (:domain homeos_adversaries)

    (:objects
        tatami_floor hallway study_floor living_floor kitchen_floor
        study_shelf sofa_top counter_top - room
        dried_fish potato_chips - item
        kumo_cam - drone
        maru_bot - roomba
    )

    (:init
        (floor_link tatami_floor hallway)
        (floor_link hallway tatami_floor)
        (floor_link hallway study_floor)
        (floor_link study_floor hallway)
        (floor_link study_floor living_floor)
        (floor_link living_floor study_floor)
        (gate_link living_floor tatami_floor)
        (gate_link tatami_floor living_floor)
        (gate_link living_floor kitchen_floor)
        (gate_link kitchen_floor living_floor)
        (air_link tatami_floor hallway)
        (air_link hallway tatami_floor)
        (air_link hallway study_floor)
        (air_link study_floor hallway)
        (air_link study_floor living_floor)
        (air_link living_floor study_floor)
        (air_link living_floor tatami_floor)
        (air_link tatami_floor living_floor)
        (air_link living_floor kitchen_floor)
        (air_link kitchen_floor living_floor)
        (air_link study_shelf sofa_top)
        (air_link sofa_top study_shelf)
        (air_link sofa_top counter_top)
        (air_link counter_top sofa_top)
        (air_link study_shelf study_floor)
        (air_link study_floor study_shelf)
        (air_link sofa_top living_floor)
        (air_link living_floor sofa_top)
        (air_link counter_top kitchen_floor)
        (air_link kitchen_floor counter_top)
        (gate_open living_floor tatami_floor)
        (gate_ok living_floor tatami_floor)
        (gate_open tatami_floor living_floor)
        (gate_ok tatami_floor living_floor)
        (gate_closed living_floor kitchen_floor)
        (gate_ok living_floor kitchen_floor)
        (gate_closed kitchen_floor living_floor)
        (gate_ok kitchen_floor living_floor)
        (at_drone kumo_cam study_shelf)
        (at_roomba maru_bot hallway)
        (drone_ready kumo_cam)
        (roomba_ready maru_bot)
        (hub_online)
    )

    (:goal
        (and
            (surveyed study_floor)
        )
    )
)
