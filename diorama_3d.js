/* ============================================================================
 * Mochi Mouse: HomeOS Heist — Refined Japanese Sunlit 3D Diorama (Three.js)
 * Features:
 *   - Translucent curved Mouse Shortcut Pipe (Tatami <-> Kitchen) with true
 *     multi-waypoint path traversal (and vertical ladder climb waypoints)
 *   - Cute Japanese Teacup stealth hiding animation (replaces flat squashing)
 *   - Detailed Mochi Mouse (glossy highlight eyes, whiskers, paws, knotted
 *     bandana, idle ear twitch) + refined Japanese miniature furniture
 *   - 3D->2D screen projection callback for world-space item pickup prompts
 * ============================================================================ */

window.MochiDiorama3D = (function () {
    let scene, camera, renderer, raycaster, pointer;
    let containerEl = null;
    let initialized = false;
    let active = true;
    let paused = false;
    let viewW = 1200, viewH = 680;
    const _projVec = new THREE.Vector3();
    let currentState = null;
    let onRoomClickCb = null;
    let onProjectCb = null;

    // Camera presets (Room Follow <-> Full House Overview, toggled via V)
    const overviewPose = { tx: 0.1, ty: 0.25, tz: 0.25, theta: 0.18, phi: 0.94, radius: 19.0 };
    const ROOM_CAM_PRESETS = {
        gugu_den:      { tx:  0.0, ty: -1.45, tz:  2.75, theta:  0.08, phi: 1.24, radius: 7.8 },
        tatami_floor:  { tx:  0.4, ty:  0.15, tz:  1.85, theta:  0.16, phi: 0.96, radius: 12.6 },
        hallway:       { tx: -4.4, ty:  0.25, tz:  1.60, theta:  0.32, phi: 0.95, radius: 12.2 },
        study_floor:   { tx: -4.4, ty:  0.55, tz: -1.65, theta:  0.28, phi: 0.92, radius: 12.6 },
        living_floor:  { tx:  0.0, ty:  0.40, tz: -1.35, theta:  0.15, phi: 0.93, radius: 12.8 },
        kitchen_floor: { tx:  4.5, ty:  0.38, tz: -1.30, theta: -0.20, phi: 0.95, radius: 12.4 },
        study_shelf:   { tx: -4.4, ty:  1.85, tz: -2.45, theta:  0.26, phi: 0.98, radius: 11.4 },
        sofa_top:      { tx:  0.0, ty:  1.35, tz: -2.35, theta:  0.14, phi: 0.98, radius: 11.6 },
        counter_top:   { tx:  4.4, ty:  1.65, tz: -2.45, theta: -0.20, phi: 0.98, radius: 11.4 }
    };
    let camMode = 'follow';
    const camCur  = { ...overviewPose };
    const camGoal = { ...overviewPose };
    let previewRoomId = null;
    let isDragging = false, dragMoved = false;
    let lastMouse = { x: 0, y: 0 };

    // Scene references
    const roomFloorMeshes = {};
    const roomHighlightRings = {};
    const worldItemMeshes = {};
    let mMouse, mMouseBody, mMouseHead, mFlippers = [], mMouseCheese, mMouseMarker, mHideCup;
    let mDrone, mDroneBody, mDroneCone, mDroneRotors = [], mDroneLens, mDroneStunRing, mDroneMarker;
    let mRoomba, mRoombaLed, mRoombaStunFluff, mRoombaMarker;
    let gateG1, gateG2, hubLedMesh, hubLight, hubLever;
    let burrowCheeseMesh, burrowSeedMesh;

    const NODE_POS = {
        study_shelf:   { x: -5.2, y: 2.28, z: -3.25, layer: 'high',  w: 3.9,  d: 1.55 },
        sofa_top:      { x:  0.0, y: 1.62, z: -3.25, layer: 'high',  w: 3.9,  d: 1.55 },
        counter_top:   { x:  5.2, y: 2.08, z: -3.25, layer: 'high',  w: 3.9,  d: 1.55 },
        study_floor:   { x: -5.2, y: 0.00, z: -2.10, layer: 'floor', w: 4.95, d: 3.95 },
        living_floor:  { x:  0.0, y: 0.00, z: -2.10, layer: 'floor', w: 4.95, d: 3.95 },
        kitchen_floor: { x:  5.2, y: 0.00, z: -2.10, layer: 'floor', w: 4.95, d: 3.95 },
        hallway:       { x: -5.2, y: 0.00, z:  2.10, layer: 'floor', w: 4.95, d: 3.95 },
        tatami_floor:  { x:  0.0, y: 0.00, z:  2.10, layer: 'floor', w: 4.95, d: 3.95 },
        gugu_den:      { x:  0.0, y: -2.05, z: 2.55, layer: 'nest',  w: 4.40, d: 3.00 }
    };

    // Waypoint-capable eased tween state
    function makeTween(x, y, z, dur) {
        const v = new THREE.Vector3(x, y, z);
        return {
            points: [v.clone()],
            segLens: [0],
            totalLen: 0,
            end: v.clone(),
            cur: v.clone(),
            t0: 0,
            dur: dur,
            moving: false,
            hopMode: true,
            facing: 0,
            targetFacing: 0
        };
    }

    const tweens = {
        mouse:  makeTween(-0.15, -1.65, 2.80, 0.62),
        drone:  makeTween(-4.30,  3.83, -3.35, 0.72),
        roomba: makeTween(-5.00,  0.04, 2.55, 0.65)
    };

    function easeInOutCubic(t) {
        return t < 0.5 ? 4 * t * t * t : 1 - Math.pow(-2 * t + 2, 3) / 2;
    }

    function setTweenPath(tw, pts, dur, hopMode, instant = false) {
        const dest = pts[pts.length - 1];
        if (instant) {
            tw.points = [dest.clone()];
            tw.segLens = [0];
            tw.totalLen = 0;
            tw.end.copy(dest);
            tw.cur.copy(dest);
            tw.moving = false;
            return;
        }
        if (tw.end.distanceToSquared(dest) < 0.001) return;
        const fullPts = [tw.cur.clone(), ...pts.map(p => p.clone())];
        const segLens = [0];
        let total = 0;
        for (let i = 1; i < fullPts.length; i++) {
            total += fullPts[i - 1].distanceTo(fullPts[i]);
            segLens.push(total);
        }
        tw.points = fullPts;
        tw.segLens = segLens;
        tw.totalLen = Math.max(0.001, total);
        tw.end.copy(dest);
        tw.dur = dur;
        tw.hopMode = hopMode;
        tw.t0 = performance.now() * 0.001;
        tw.moving = true;
    }

    function samplePolyline(tw, easedT) {
        const dist = easedT * tw.totalLen;
        let idx = 1;
        while (idx < tw.segLens.length - 1 && tw.segLens[idx] < dist) idx++;
        const d0 = tw.segLens[idx - 1], d1 = tw.segLens[idx];
        const localT = (d1 > d0) ? (dist - d0) / (d1 - d0) : 1;
        const p0 = tw.points[idx - 1], p1 = tw.points[idx];
        const pos = new THREE.Vector3().lerpVectors(p0, p1, localT);
        const dx = p1.x - p0.x, dz = p1.z - p0.z;
        if (dx * dx + dz * dz > 0.002) {
            tw.targetFacing = Math.atan2(dx, dz);
        }
        return pos;
    }

    /* -------------------- Rich Matte Procedural Textures -------------------- */
    function makeCanvasTex(size, drawFn, repeatX = 1, repeatY = 1) {
        const c = document.createElement('canvas');
        c.width = size; c.height = size;
        drawFn(c.getContext('2d'), size);
        const tex = new THREE.CanvasTexture(c);
        tex.wrapS = THREE.RepeatWrapping;
        tex.wrapT = THREE.RepeatWrapping;
        tex.repeat.set(repeatX, repeatY);
        tex.anisotropy = 4;
        tex.encoding = THREE.sRGBEncoding;
        return tex;
    }

    function createTatamiTex() {
        return makeCanvasTex(256, (ctx, s) => {
            ctx.fillStyle = '#9db376';
            ctx.fillRect(0, 0, s, s);
            for (let y = 0; y < s; y += 3) {
                ctx.fillStyle = (y % 6 === 0) ? 'rgba(65,82,42,0.20)' : 'rgba(225,235,195,0.14)';
                ctx.fillRect(0, y, s, 1.5);
            }
            ctx.fillStyle = '#4e6138';
            ctx.fillRect(0, 0, s, 14); ctx.fillRect(0, s - 14, s, 14);
            ctx.fillRect(0, 0, 11, s); ctx.fillRect(s - 11, 0, 11, s);
            ctx.strokeStyle = 'rgba(210,222,175,0.32)';
            ctx.lineWidth = 2;
            ctx.strokeRect(13, 16, s - 26, s - 32);
        });
    }

    function createWoodTex(base = '#ba8c5c', dark = '#8a6139') {
        return makeCanvasTex(256, (ctx, s) => {
            ctx.fillStyle = base;
            ctx.fillRect(0, 0, s, s);
            const planks = 6, ph = s / planks;
            for (let i = 0; i < planks; i++) {
                ctx.fillStyle = i % 2 === 0 ? 'rgba(255,235,205,0.08)' : 'rgba(72,44,18,0.09)';
                ctx.fillRect(0, i * ph, s, ph);
                ctx.fillStyle = dark;
                ctx.fillRect(0, i * ph, s, 2.5);
                ctx.strokeStyle = 'rgba(75,45,20,0.16)';
                ctx.lineWidth = 1.2;
                for (let g = 0; g < 3; g++) {
                    const gy = i * ph + 8 + g * 12;
                    ctx.beginPath();
                    ctx.moveTo(0, gy);
                    ctx.bezierCurveTo(s * 0.35, gy + 2, s * 0.65, gy - 2, s, gy);
                    ctx.stroke();
                }
            }
        });
    }

    function createTileTex() {
        return makeCanvasTex(256, (ctx, s) => {
            const n = 4, step = s / n;
            for (let y = 0; y < n; y++) {
                for (let x = 0; x < n; x++) {
                    ctx.fillStyle = (x + y) % 2 === 0 ? '#b7c8cb' : '#9fb5ba';
                    ctx.fillRect(x * step, y * step, step, step);
                    ctx.strokeStyle = '#7c9499';
                    ctx.lineWidth = 2.5;
                    ctx.strokeRect(x * step, y * step, step, step);
                }
            }
        }, 1.5, 1.5);
    }

    function createShojiTex() {
        return makeCanvasTex(256, (ctx, s) => {
            const grad = ctx.createLinearGradient(0, 0, 0, s);
            grad.addColorStop(0, '#ebd9b3'); grad.addColorStop(1, '#d7be90');
            ctx.fillStyle = grad; ctx.fillRect(0, 0, s, s);
            ctx.strokeStyle = '#744e29'; ctx.lineWidth = 8; ctx.strokeRect(3, 3, s - 6, s - 6);
            ctx.lineWidth = 4.5;
            for (let i = 1; i < 4; i++) {
                ctx.beginPath(); ctx.moveTo((s / 4) * i, 0); ctx.lineTo((s / 4) * i, s); ctx.stroke();
                ctx.beginPath(); ctx.moveTo(0, (s / 4) * i); ctx.lineTo(s, (s / 4) * i); ctx.stroke();
            }
        }, 3, 1);
    }

    function createPlasterTex() {
        return makeCanvasTex(128, (ctx, s) => {
            ctx.fillStyle = '#ddd0b6'; ctx.fillRect(0, 0, s, s);
            for (let i = 0; i < 420; i++) {
                const x = (i * 37) % s, y = (i * 73) % s;
                ctx.fillStyle = i % 2 === 0 ? 'rgba(120,95,62,0.08)' : 'rgba(255,248,232,0.08)';
                ctx.fillRect(x, y, 2, 2);
            }
        }, 2, 1);
    }

    function createContactShadow(radius) {
        const c = document.createElement('canvas');
        c.width = 64; c.height = 64;
        const ctx = c.getContext('2d');
        const g = ctx.createRadialGradient(32, 32, 4, 32, 32, 30);
        g.addColorStop(0, 'rgba(38,24,12,0.42)');
        g.addColorStop(0.6, 'rgba(38,24,12,0.18)');
        g.addColorStop(1, 'rgba(38,24,12,0.0)');
        ctx.fillStyle = g; ctx.fillRect(0, 0, 64, 64);
        const tex = new THREE.CanvasTexture(c);
        const mesh = new THREE.Mesh(
            new THREE.PlaneGeometry(radius * 2, radius * 2),
            new THREE.MeshBasicMaterial({ map: tex, transparent: true, depthWrite: false })
        );
        mesh.rotation.x = -Math.PI / 2;
        mesh.position.y = 0.02;
        return mesh;
    }

    /* -------------------- Architecture, Walls, Pipe & Refined Furniture -------------------- */
    let plasterMat, trimMat;

    function addCutawayWall(x, z, lenX, lenZ, height = 1.28) {
        const g = new THREE.Group();
        const wall = new THREE.Mesh(new THREE.BoxGeometry(lenX, height, lenZ), plasterMat);
        wall.position.set(x, height / 2, z);
        wall.castShadow = true; wall.receiveShadow = true;
        g.add(wall);
        const cap = new THREE.Mesh(new THREE.BoxGeometry(lenX + 0.04, 0.11, lenZ + 0.04), trimMat);
        cap.position.set(x, height + 0.04, z); cap.castShadow = true; g.add(cap);
        const base = new THREE.Mesh(new THREE.BoxGeometry(lenX + 0.03, 0.15, lenZ + 0.03), trimMat);
        base.position.set(x, 0.075, z); g.add(base);
        scene.add(g);
    }

    function addDoorPosts(x, z, alongX) {
        const postGeo = new THREE.BoxGeometry(0.19, 1.38, 0.19);
        [-0.95, 0.95].forEach(d => {
            const p = new THREE.Mesh(postGeo, trimMat);
            p.position.set(alongX ? x + d : x, 0.69, alongX ? z : z + d);
            p.castShadow = true;
            scene.add(p);
        });
    }

    function buildHouse() {
        const tatamiTex  = createTatamiTex();
        const woodTex    = createWoodTex('#ba8c5c', '#8a6139');
        const darkWood   = createWoodTex('#8d5f36', '#654020');
        const tileTex    = createTileTex();
        const shojiTex   = createShojiTex();
        const plasterTex = createPlasterTex();

        plasterMat = new THREE.MeshStandardMaterial({ map: plasterTex, roughness: 0.96, metalness: 0.0 });
        trimMat    = new THREE.MeshStandardMaterial({ color: 0x6b4626, roughness: 0.88, metalness: 0.0 });

        const plinthMat = new THREE.MeshStandardMaterial({ map: darkWood, roughness: 0.92 });
        const plinthBack = new THREE.Mesh(new THREE.BoxGeometry(15.8, 0.36, 4.35), plinthMat);
        plinthBack.position.set(0.0, -0.22, -2.1); plinthBack.receiveShadow = true; scene.add(plinthBack);
        const plinthLeft = new THREE.Mesh(new THREE.BoxGeometry(5.3, 0.36, 4.25), plinthMat);
        plinthLeft.position.set(-5.25, -0.22, 2.15); plinthLeft.receiveShadow = true; scene.add(plinthLeft);
        const plinthRight = new THREE.Mesh(new THREE.BoxGeometry(5.3, 0.36, 4.25), plinthMat);
        plinthRight.position.set(5.25, -0.22, 2.15); plinthRight.receiveShadow = true; scene.add(plinthRight);

        const backWall = new THREE.Mesh(new THREE.BoxGeometry(15.8, 4.35, 0.20), new THREE.MeshStandardMaterial({ map: shojiTex, roughness: 0.95 }));
        backWall.position.set(0.0, 2.05, -4.18); backWall.receiveShadow = true; scene.add(backWall);
        const leftWall = new THREE.Mesh(new THREE.BoxGeometry(0.20, 4.35, 8.45), new THREE.MeshStandardMaterial({ map: woodTex, roughness: 0.92 }));
        leftWall.position.set(-7.80, 2.05, 0.05); leftWall.receiveShadow = true; scene.add(leftWall);

        const topBeamBack = new THREE.Mesh(new THREE.BoxGeometry(16.0, 0.24, 0.30), trimMat);
        topBeamBack.position.set(0, 4.22, -4.18); scene.add(topBeamBack);
        const topBeamLeft = new THREE.Mesh(new THREE.BoxGeometry(0.30, 0.24, 8.6), trimMat);
        topBeamLeft.position.set(-7.80, 4.22, 0.05); scene.add(topBeamLeft);

        const floorSpecs = {
            study_floor: { map: woodTex }, living_floor: { map: tatamiTex },
            kitchen_floor: { map: tileTex }, hallway: { map: woodTex }, tatami_floor: { map: tatamiTex }
        };
        for (const [id, spec] of Object.entries(floorSpecs)) {
            const p = NODE_POS[id];
            const mesh = new THREE.Mesh(
                new THREE.BoxGeometry(p.w, 0.14, p.d),
                new THREE.MeshStandardMaterial({ map: spec.map, roughness: 0.94, metalness: 0.0 })
            );
            mesh.position.set(p.x, -0.02, p.z);
            mesh.receiveShadow = true;
            mesh.userData.roomId = id;
            scene.add(mesh);
            roomFloorMeshes[id] = mesh;
            addRoomDecorators(id, p.x, 0.06, p.z, p.w - 0.25, p.d - 0.25);
        }

        // Interior Cutaway Walls
        addCutawayWall(-2.6, -3.40, 0.22, 1.45, 1.35);
        addCutawayWall(-2.6, -0.35, 0.22, 0.85, 1.35);
        addDoorPosts(-2.6, -1.72, false);

        addCutawayWall(2.6, -3.55, 0.22, 1.15, 1.35);
        addCutawayWall(2.6, -0.45, 0.22, 0.95, 1.35);

        addCutawayWall(-6.95, 0.0, 1.55, 0.22, 1.25);
        addCutawayWall(-3.45, 0.0, 1.55, 0.22, 1.25);
        addDoorPosts(-5.2, 0.0, true);

        addCutawayWall(-1.90, 0.0, 1.25, 0.22, 1.25);
        addCutawayWall( 1.90, 0.0, 1.25, 0.22, 1.25);

        addCutawayWall(-2.6, 0.60, 0.22, 1.10, 1.20);
        addCutawayWall(-2.6, 3.55, 0.22, 1.10, 1.20);
        addDoorPosts(-2.6, 2.05, false);

        addCutawayWall(5.2, 0.0, 5.05, 0.22, 1.20);
        addCutawayWall(2.6, 2.1, 0.22, 4.05, 1.15);
        addCutawayWall(7.78, -2.1, 0.20, 4.25, 0.85);

        // Living Room Rug + Cute Low Japanese Chabudai Tea Table
        const rug = new THREE.Mesh(
            new THREE.CylinderGeometry(1.42, 1.44, 0.04, 30),
            new THREE.MeshStandardMaterial({ color: 0xd9c29e, roughness: 0.98 })
        );
        rug.position.set(0.0, 0.07, -1.40); rug.receiveShadow = true; scene.add(rug);
        const rugBorder = new THREE.Mesh(
            new THREE.TorusGeometry(1.40, 0.055, 8, 30),
            new THREE.MeshStandardMaterial({ color: 0xb86b43, roughness: 0.95 })
        );
        rugBorder.rotation.x = Math.PI / 2; rugBorder.position.set(0.0, 0.08, -1.40); scene.add(rugBorder);
        buildChabudaiTable(0.0, -1.35, darkWood);

        // Wooden hatch frame on Tatami Floor above Burrow ladder
        const hatchFrame = new THREE.Mesh(
            new THREE.BoxGeometry(1.05, 0.06, 0.85),
            new THREE.MeshStandardMaterial({ color: 0x734a26, roughness: 0.88 })
        );
        hatchFrame.position.set(-1.35, 0.07, 2.30);
        scene.add(hatchFrame);
        const hatchHole = new THREE.Mesh(
            new THREE.PlaneGeometry(0.76, 0.56),
            new THREE.MeshBasicMaterial({ color: 0x3b2412 })
        );
        hatchHole.rotation.x = -Math.PI / 2;
        hatchHole.position.set(-1.35, 0.105, 2.30);
        scene.add(hatchHole);

        // Refined Furniture
        buildBookshelf(NODE_POS.study_shelf, darkWood);
        buildSofa(NODE_POS.sofa_top);
        buildKitchenCounter(NODE_POS.counter_top, darkWood);

        // High bridging shelves
        const ledgeMat = new THREE.MeshStandardMaterial({ color: 0x9b6e41, roughness: 0.88 });
        [-2.6, 2.6].forEach(lx => {
            const ledge = new THREE.Mesh(new THREE.BoxGeometry(1.4, 0.12, 0.65), ledgeMat);
            ledge.position.set(lx, 1.88, -3.45);
            scene.add(ledge);
        });

        buildMouseBurrow(NODE_POS.gugu_den, woodTex, darkWood);
        buildHallwayHub();
        buildShortcutPipe(); // Replaced stepping dots with real translucent curved pipe!

        gateG1 = buildSmartGate(0.0, 0.04, 0.0, 0);
        gateG2 = buildSmartGate(2.6, 0.04, -1.95, Math.PI / 2);
    }

    function buildChabudaiTable(x, z, woodTex) {
        const g = new THREE.Group();
        const top = new THREE.Mesh(
            new THREE.CylinderGeometry(0.68, 0.68, 0.07, 24),
            new THREE.MeshStandardMaterial({ map: woodTex, roughness: 0.8 })
        );
        top.position.set(x, 0.36, z); top.castShadow = true; top.receiveShadow = true;
        g.add(top);
        const legMat = new THREE.MeshStandardMaterial({ color: 0x6b4522, roughness: 0.85 });
        [[-0.36,-0.36],[0.36,-0.36],[-0.36,0.36],[0.36,0.36]].forEach(([dx,dz]) => {
            const leg = new THREE.Mesh(new THREE.CylinderGeometry(0.045, 0.04, 0.32, 8), legMat);
            leg.position.set(x + dx, 0.18, z + dz);
            g.add(leg);
        });
        // Tiny ceramic matcha cup & saucer on table
        const cup = new THREE.Mesh(
            new THREE.CylinderGeometry(0.09, 0.075, 0.12, 14),
            new THREE.MeshStandardMaterial({ color: 0x7aa884, roughness: 0.5 })
        );
        cup.position.set(x + 0.18, 0.45, z - 0.10);
        g.add(cup);
        scene.add(g);
    }

    function buildWallVentGrille(x, y, z, rotY) {
        const g = new THREE.Group();
        g.position.set(x, y, z);
        g.rotation.y = rotY;
        const frameMat = new THREE.MeshStandardMaterial({ color: 0x6f7a82, roughness: 0.45, metalness: 0.55 });
        const darkBack = new THREE.MeshStandardMaterial({ color: 0x262c30, roughness: 0.9 });

        // Outer metallic flange plate + dark recessed opening
        const plate = new THREE.Mesh(new THREE.BoxGeometry(0.92, 0.84, 0.08), frameMat);
        plate.castShadow = true;
        g.add(plate);

        const recess = new THREE.Mesh(new THREE.BoxGeometry(0.74, 0.66, 0.09), darkBack);
        recess.position.z = 0.008;
        g.add(recess);

        // 4 crisp angled louver slats
        for (let i = 0; i < 4; i++) {
            const slat = new THREE.Mesh(new THREE.BoxGeometry(0.72, 0.06, 0.09), frameMat);
            slat.position.set(0, -0.21 + i * 0.14, 0.035);
            slat.rotation.x = 0.35;
            g.add(slat);
        }
        scene.add(g);
    }

    function buildShortcutPipe() {
        // Simple, clean, solid opaque brushed-metal HVAC duct + wall vent grilles
        const metalMat = new THREE.MeshStandardMaterial({
            color: 0x8d98a1,
            roughness: 0.44,
            metalness: 0.52
        });
        const curve = new THREE.CatmullRomCurve3([
            new THREE.Vector3(2.60, 0.40, 2.10),
            new THREE.Vector3(4.15, 0.40, 2.08),
            new THREE.Vector3(5.05, 0.40, 1.82),
            new THREE.Vector3(5.20, 0.40, 0.95),
            new THREE.Vector3(5.20, 0.40, 0.00)
        ]);
        const pipe = new THREE.Mesh(new THREE.TubeGeometry(curve, 24, 0.33, 16, false), metalMat);
        pipe.castShadow = true;
        pipe.receiveShadow = true;
        scene.add(pipe);

        // Metallic louver vent grilles mounted flush on both Tatami & Kitchen walls
        buildWallVentGrille(2.71, 0.42, 2.10, Math.PI / 2);
        buildWallVentGrille(2.49, 0.42, 2.10, -Math.PI / 2);
        buildWallVentGrille(5.20, 0.42, 0.11, 0);
        buildWallVentGrille(5.20, 0.42, -0.11, Math.PI);
    }

    function addRoomDecorators(id, x, y, z, w, d) {
        const ringGeo = new THREE.EdgesGeometry(new THREE.BoxGeometry(w, 0.06, d));
        const ringMat = new THREE.LineBasicMaterial({ color: 0xd97324, transparent: true, opacity: 0.0 });
        const ring = new THREE.LineSegments(ringGeo, ringMat);
        ring.position.set(x, y + 0.04, z);
        scene.add(ring);
        roomHighlightRings[id] = ring;

    }

    function buildBookshelf(p, woodTex) {
        const g = new THREE.Group();
        const mat = new THREE.MeshStandardMaterial({ map: woodTex, roughness: 0.88 });
        const darkRecess = new THREE.MeshStandardMaterial({ color: 0x5c3c1e, roughness: 0.92 });
        const body = new THREE.Mesh(new THREE.BoxGeometry(3.8, 2.15, 1.35), mat);
        body.position.set(p.x, 1.08, p.z); body.castShadow = true; body.receiveShadow = true;
        body.userData.roomId = 'study_shelf'; g.add(body);

        // Recessed shelf niche on front face
        const niche = new THREE.Mesh(new THREE.BoxGeometry(3.45, 0.72, 0.14), darkRecess);
        niche.position.set(p.x, 1.36, p.z + 0.62); g.add(niche);

        const top = new THREE.Mesh(new THREE.BoxGeometry(3.95, 0.15, 1.48), mat);
        top.position.set(p.x, 2.20, p.z); top.castShadow = true; top.receiveShadow = true;
        top.userData.roomId = 'study_shelf'; g.add(top);
        roomFloorMeshes.study_shelf = top;

        const colors = [0xc96f5d, 0x5c8f7d, 0xc99c42, 0x6a84b0, 0xb56d8c, 0x7da362];
        for (let i = 0; i < 10; i++) {
            const bk = new THREE.Mesh(
                new THREE.BoxGeometry(0.26, 0.50 + (i % 3) * 0.07, 0.34),
                new THREE.MeshStandardMaterial({ color: colors[i % colors.length], roughness: 0.85 })
            );
            bk.position.set(p.x - 1.52 + i * 0.34, 1.32, p.z + 0.58);
            bk.castShadow = true; g.add(bk);
        }
        // Cute small potted succulent on left corner of bookshelf
        const pot = new THREE.Mesh(new THREE.CylinderGeometry(0.16, 0.12, 0.22, 12), new THREE.MeshStandardMaterial({ color: 0xc47552, roughness: 0.85 }));
        pot.position.set(p.x - 1.45, 2.38, p.z - 0.15); g.add(pot);
        const plant = new THREE.Mesh(new THREE.DodecahedronGeometry(0.18, 0), new THREE.MeshStandardMaterial({ color: 0x64945c, roughness: 0.9 }));
        plant.position.set(p.x - 1.45, 2.58, p.z - 0.15); g.add(plant);

        scene.add(g);
        addRoomDecorators('study_shelf', p.x, p.y + 0.01, p.z, 3.8, 1.38);
    }

    function buildSofa(p) {
        const g = new THREE.Group();
        const fabric     = new THREE.MeshStandardMaterial({ color: 0xc28372, roughness: 0.95 });
        const fabricDark = new THREE.MeshStandardMaterial({ color: 0xa86b5b, roughness: 0.95 });
        const cushionMat = new THREE.MeshStandardMaterial({ color: 0xe3cfb3, roughness: 0.95 });
        const sageMat    = new THREE.MeshStandardMaterial({ color: 0x76996e, roughness: 0.95 });

        const seat = new THREE.Mesh(new THREE.BoxGeometry(3.75, 0.62, 1.48), fabricDark);
        seat.position.set(p.x, 0.52, p.z + 0.12); seat.castShadow = true; seat.receiveShadow = true;
        seat.userData.roomId = 'sofa_top'; g.add(seat);

        // Twin plush seat cushions
        [-0.86, 0.86].forEach(dx => {
            const sc = new THREE.Mesh(new THREE.BoxGeometry(1.66, 0.24, 1.24), fabric);
            sc.position.set(p.x + dx, 0.90, p.z + 0.18); sc.castShadow = true; sc.receiveShadow = true;
            sc.userData.roomId = 'sofa_top'; g.add(sc);
        });

        const back = new THREE.Mesh(new THREE.BoxGeometry(3.8, 1.42, 0.64), fabric);
        back.position.set(p.x, 0.92, p.z - 0.32); back.castShadow = true; back.receiveShadow = true;
        back.userData.roomId = 'sofa_top'; g.add(back);
        roomFloorMeshes.sofa_top = back;

        [-1.78, 1.78].forEach(dx => {
            const arm = new THREE.Mesh(new THREE.BoxGeometry(0.36, 1.02, 1.52), fabric);
            arm.position.set(p.x + dx, 0.78, p.z + 0.1); arm.castShadow = true; g.add(arm);
        });
        const p1 = new THREE.Mesh(new THREE.BoxGeometry(0.62, 0.48, 0.22), cushionMat);
        p1.position.set(p.x - 1.0, 1.22, p.z + 0.14); p1.rotation.z = 0.18; g.add(p1);
        const p2 = new THREE.Mesh(new THREE.BoxGeometry(0.56, 0.46, 0.22), sageMat);
        p2.position.set(p.x + 1.0, 1.20, p.z + 0.16); p2.rotation.z = -0.16; g.add(p2);

        scene.add(g);
        addRoomDecorators('sofa_top', p.x, p.y + 0.01, p.z - 0.1, 3.7, 1.3);
    }

    function buildKitchenCounter(p, darkWood) {
        const g = new THREE.Group();
        const cabMat   = new THREE.MeshStandardMaterial({ color: 0x6f8f7e, roughness: 0.86 });
        const doorMat  = new THREE.MeshStandardMaterial({ color: 0x5c7a6b, roughness: 0.88 });
        const knobMat  = new THREE.MeshStandardMaterial({ color: 0xd1a352, roughness: 0.45, metalness: 0.4 });
        const topMat   = new THREE.MeshStandardMaterial({ map: darkWood, roughness: 0.82 });

        const cab = new THREE.Mesh(new THREE.BoxGeometry(3.85, 1.92, 1.35), cabMat);
        cab.position.set(p.x, 0.96, p.z); cab.castShadow = true; cab.receiveShadow = true;
        cab.userData.roomId = 'counter_top'; g.add(cab);

        // Cabinet door panels & brass knobs
        [-1.15, 0.0, 1.15].forEach(dx => {
            const door = new THREE.Mesh(new THREE.BoxGeometry(0.95, 1.35, 0.06), doorMat);
            door.position.set(p.x + dx, 0.92, p.z + 0.68); g.add(door);
            const knob = new THREE.Mesh(new THREE.SphereGeometry(0.055, 10, 10), knobMat);
            knob.position.set(p.x + dx + 0.30, 1.05, p.z + 0.73); g.add(knob);
        });

        const top = new THREE.Mesh(new THREE.BoxGeometry(4.0, 0.17, 1.48), topMat);
        top.position.set(p.x, 2.00, p.z); top.castShadow = true; top.receiveShadow = true;
        top.userData.roomId = 'counter_top'; g.add(top);
        roomFloorMeshes.counter_top = top;

        // Wooden cutting board + terracotta kettle
        const board = new THREE.Mesh(new THREE.BoxGeometry(0.85, 0.05, 0.56), new THREE.MeshStandardMaterial({ color: 0xc99c68, roughness: 0.85 }));
        board.position.set(p.x - 0.95, 2.11, p.z + 0.05); g.add(board);

        const kettle = new THREE.Mesh(new THREE.CylinderGeometry(0.22, 0.30, 0.36, 16), new THREE.MeshStandardMaterial({ color: 0xc96d4b, roughness: 0.55 }));
        kettle.position.set(p.x + 1.25, 2.26, p.z - 0.15); kettle.castShadow = true; g.add(kettle);
        const lid = new THREE.Mesh(new THREE.SphereGeometry(0.07, 10, 10), knobMat);
        lid.position.set(p.x + 1.25, 2.47, p.z - 0.15); g.add(lid);

        scene.add(g);
        addRoomDecorators('counter_top', p.x, p.y + 0.01, p.z, 3.85, 1.38);
    }

    function buildMouseBurrow(p, woodTex, darkWood) {
        const g = new THREE.Group();
        const floor = new THREE.Mesh(new THREE.BoxGeometry(p.w, 0.20, p.d), new THREE.MeshStandardMaterial({ map: woodTex, roughness: 0.92 }));
        floor.position.set(p.x, p.y - 0.10, p.z); floor.receiveShadow = true;
        floor.userData.roomId = 'gugu_den'; g.add(floor);
        roomFloorMeshes.gugu_den = floor;

        const wallMat = new THREE.MeshStandardMaterial({ map: darkWood, roughness: 0.92 });
        const bWall = new THREE.Mesh(new THREE.BoxGeometry(p.w, 1.90, 0.16), wallMat);
        bWall.position.set(p.x, p.y + 0.90, p.z - p.d / 2); g.add(bWall);
        const lWall = new THREE.Mesh(new THREE.BoxGeometry(0.16, 1.90, p.d), wallMat);
        lWall.position.set(p.x - p.w / 2, p.y + 0.90, p.z); g.add(lWall);
        const rWall = new THREE.Mesh(new THREE.BoxGeometry(0.16, 1.90, p.d), wallMat);
        rWall.position.set(p.x + p.w / 2, p.y + 0.90, p.z); g.add(rWall);

        const ladMat = new THREE.MeshStandardMaterial({ color: 0x6e4722, roughness: 0.85 });
        [-0.24, 0.24].forEach(dx => {
            const rail = new THREE.Mesh(new THREE.CylinderGeometry(0.038, 0.038, 2.08, 8), ladMat);
            rail.position.set(p.x - 1.35 + dx, p.y + 1.02, p.z - 0.25); g.add(rail);
        });
        for (let r = 0; r < 6; r++) {
            const rung = new THREE.Mesh(new THREE.CylinderGeometry(0.028, 0.028, 0.52, 8), ladMat);
            rung.rotation.z = Math.PI / 2; rung.position.set(p.x - 1.35, p.y + 0.22 + r * 0.32, p.z - 0.25); g.add(rung);
        }

        const bed = new THREE.Mesh(new THREE.CylinderGeometry(0.72, 0.78, 0.16, 22), new THREE.MeshStandardMaterial({ color: 0xc97b6d, roughness: 0.96 }));
        bed.position.set(p.x + 1.05, p.y + 0.08, p.z - 0.1); g.add(bed);

        const glow = new THREE.PointLight(0xffcb78, 0.62, 6.5);
        glow.position.set(p.x, p.y + 1.0, p.z + 0.8); g.add(glow);

        burrowCheeseMesh = createDriedFishMesh();
        burrowCheeseMesh.position.set(p.x + 1.05, p.y + 0.28, p.z + 0.75); burrowCheeseMesh.visible = false; g.add(burrowCheeseMesh);

        burrowSeedMesh = createChipsBagMesh();
        burrowSeedMesh.position.set(p.x + 0.25, p.y + 0.26, p.z + 0.75); burrowSeedMesh.visible = false; g.add(burrowSeedMesh);

        scene.add(g);
        addRoomDecorators('gugu_den', p.x, p.y + 0.02, p.z, p.w - 0.24, p.d - 0.24);
    }

    function buildHallwayHub() {
        const g = new THREE.Group();
        const box = new THREE.Mesh(new THREE.BoxGeometry(0.36, 0.95, 0.80), new THREE.MeshStandardMaterial({ color: 0x323d45, roughness: 0.65 }));
        box.position.set(-7.50, 1.05, 2.10); box.castShadow = true; g.add(box);

        // Animated breaker toggle handle!
        hubLever = new THREE.Mesh(new THREE.BoxGeometry(0.18, 0.22, 0.08), new THREE.MeshStandardMaterial({ color: 0xd96b43, roughness: 0.5 }));
        hubLever.position.set(-7.28, 0.86, 2.26);
        hubLever.rotation.z = -0.45;
        g.add(hubLever);

        hubLedMesh = new THREE.Mesh(new THREE.SphereGeometry(0.10, 12, 12), new THREE.MeshBasicMaterial({ color: 0x2ecc71 }));
        hubLedMesh.position.set(-7.28, 1.20, 2.02); g.add(hubLedMesh);

        hubLight = new THREE.PointLight(0x2ecc71, 0.32, 3.0);
        hubLight.position.set(-7.0, 1.16, 2.10); g.add(hubLight);

        const dock = new THREE.Mesh(new THREE.CylinderGeometry(0.65, 0.68, 0.04, 26), new THREE.MeshStandardMaterial({ color: 0x4b5c66, roughness: 0.75 }));
        dock.position.set(-6.55, 0.07, 2.10); g.add(dock);

        scene.add(g);
    }

    function buildSmartGate(x, y, z, rotY) {
        const g = new THREE.Group();
        g.position.set(x, y, z); g.rotation.y = rotY;
        [-1.22, 1.22].forEach(dx => {
            const post = new THREE.Mesh(new THREE.BoxGeometry(0.20, 1.38, 0.26), trimMat);
            post.position.set(dx, 0.69, 0); post.castShadow = true; g.add(post);
        });
        const topBar = new THREE.Mesh(new THREE.BoxGeometry(2.64, 0.16, 0.28), trimMat);
        topBar.position.set(0, 1.36, 0); g.add(topBar);

        const panelMat = new THREE.MeshStandardMaterial({ color: 0xc94f40, transparent: true, opacity: 0.80, roughness: 0.42 });
        const panel = new THREE.Group();
        panel.position.set(0, 0.60, 0);
        const glass = new THREE.Mesh(new THREE.BoxGeometry(2.26, 1.12, 0.08), panelMat);
        panel.add(glass);
        const railMat = new THREE.MeshStandardMaterial({ color: 0x3b2c22, roughness: 0.65 });
        [-0.32, 0.0, 0.32].forEach(ry => {
            const rail = new THREE.Mesh(new THREE.BoxGeometry(2.26, 0.055, 0.11), railMat);
            rail.position.y = ry;
            panel.add(rail);
        });
        g.add(panel);

        const ledMat = new THREE.MeshBasicMaterial({ color: 0xd9534f });
        const led = new THREE.Mesh(new THREE.BoxGeometry(0.82, 0.11, 0.32), ledMat);
        led.position.set(0, 1.40, 0); g.add(led);

        scene.add(g);
        return { group: g, panel, panelMat, ledMat, targetY: 0.60 };
    }

    function createOverheadMarker(hexColor, scale = 1.0) {
        const geo = new THREE.ConeGeometry(0.16 * scale, 0.25 * scale, 4);
        geo.rotateX(Math.PI);
        const mat = new THREE.MeshStandardMaterial({ color: hexColor, emissive: hexColor, emissiveIntensity: 0.20, roughness: 0.5 });
        return new THREE.Mesh(geo, mat);
    }

    function createPlushTex(baseHex = '#2a2b2f') {
        return makeCanvasTex(128, (ctx, s) => {
            ctx.fillStyle = baseHex;
            ctx.fillRect(0, 0, s, s);
            for (let i = 0; i < 650; i++) {
                const x = (i * 41) % s, y = (i * 89) % s;
                ctx.fillStyle = i % 2 === 0 ? 'rgba(255,255,255,0.045)' : 'rgba(0,0,0,0.08)';
                ctx.fillRect(x, y, 2, 2);
            }
        }, 2, 2);
    }

    function createGuguFaceTex() {
        // 512x512 1:1 Planar-UV Nendoroid Faceplate (ZERO equirectangular stretching!)
        const c = document.createElement('canvas');
        c.width = 512; c.height = 512;
        const ctx = c.getContext('2d');
        ctx.clearRect(0, 0, 512, 512);

        // Clip cleanly to circular faceplate
        ctx.save();
        ctx.beginPath();
        ctx.arc(256, 256, 242, 0, Math.PI * 2);
        ctx.clip();

        // Warm soft chibi peach skin with subtle radial shading
        const skinGrad = ctx.createRadialGradient(256, 270, 40, 256, 256, 250);
        skinGrad.addColorStop(0, '#fde7d8');
        skinGrad.addColorStop(1, '#f4cfb7');
        ctx.fillStyle = skinGrad;
        ctx.fillRect(0, 0, 512, 512);

        // Soft rosy cheek glows (symmetrical)
        [[146, 336], [366, 336]].forEach(([cx, cy]) => {
            const g = ctx.createRadialGradient(cx, cy, 4, cx, cy, 48);
            g.addColorStop(0, 'rgba(242,135,128,0.44)');
            g.addColorStop(1, 'rgba(242,135,128,0)');
            ctx.fillStyle = g;
            ctx.fillRect(cx - 52, cy - 52, 104, 104);
        });

        // Neat symmetrical anime blush marks (///)
        ctx.strokeStyle = 'rgba(224,112,102,0.52)';
        ctx.lineWidth = 3.2;
        ctx.lineCap = 'round';
        [124, 138, 152, 354, 368, 382].forEach(bx => {
            ctx.beginPath();
            ctx.moveTo(bx, 348);
            ctx.lineTo(bx + 7, 332);
            ctx.stroke();
        });

        // Symmetrical clean anime chibi eyes (smooth Bezier lashes + slate-blue->amber iris)
        function drawCleanAnimeEye(cx, cy, isRight) {
            ctx.save();
            // Sclera (clean rounded almond)
            ctx.fillStyle = '#ffffff';
            ctx.beginPath();
            ctx.ellipse(cx, cy + 4, 46, 38, 0, 0, Math.PI * 2);
            ctx.fill();

            // Clip iris strictly inside sclera so lines stay ultra-clean!
            ctx.save();
            ctx.beginPath();
            ctx.ellipse(cx, cy + 4, 45, 37, 0, 0, Math.PI * 2);
            ctx.clip();

            // Iris gradient matching reference (cool slate-grey top -> warm amber bottom)
            const irisGrad = ctx.createLinearGradient(cx, cy - 30, cx, cy + 38);
            irisGrad.addColorStop(0.0, '#2e3540');
            irisGrad.addColorStop(0.38, '#536478');
            irisGrad.addColorStop(0.72, '#a88a68');
            irisGrad.addColorStop(1.0, '#dfb882');
            ctx.fillStyle = irisGrad;
            ctx.beginPath();
            ctx.ellipse(cx, cy + 6, 34, 34, 0, 0, Math.PI * 2);
            ctx.fill();

            // Dark iris rim ring for crisp anime definition
            ctx.strokeStyle = '#2d333d';
            ctx.lineWidth = 3.2;
            ctx.stroke();

            // Soft center pupil
            ctx.fillStyle = '#232830';
            ctx.beginPath();
            ctx.ellipse(cx, cy + 5, 14, 16, 0, 0, Math.PI * 2);
            ctx.fill();

            // Crisp catchlight highlights
            ctx.fillStyle = '#ffffff';
            ctx.beginPath(); ctx.arc(cx - 13, cy - 10, 9.5, 0, Math.PI * 2); ctx.fill();
            ctx.beginPath(); ctx.arc(cx + 13, cy + 14, 4.5, 0, Math.PI * 2); ctx.fill();
            ctx.restore();

            // Smooth thick Bezier upper eyelash arch
            ctx.strokeStyle = '#311f18';
            ctx.lineWidth = 10.5;
            ctx.lineCap = 'round';
            ctx.beginPath();
            ctx.moveTo(cx - 48, cy - 4);
            ctx.quadraticCurveTo(cx, cy - 46, cx + 48, cy - 4);
            ctx.stroke();

            // Subtle outer corner wing
            ctx.lineWidth = 6.0;
            const wingX = isRight ? cx + 45 : cx - 45;
            ctx.beginPath();
            ctx.moveTo(wingX, cy - 6);
            ctx.lineTo(wingX + (isRight ? 10 : -10), cy - 14);
            ctx.stroke();

            // Thin clean lower lid curve
            ctx.strokeStyle = 'rgba(95,62,48,0.45)';
            ctx.lineWidth = 3.2;
            ctx.beginPath();
            ctx.moveTo(cx - 28, cy + 37);
            ctx.quadraticCurveTo(cx, cy + 44, cx + 28, cy + 37);
            ctx.stroke();
            ctx.restore();
        }

        drawCleanAnimeEye(172, 276, false);
        drawCleanAnimeEye(340, 276, true);

        // Tiny clean chibi mouth
        ctx.strokeStyle = '#6c4234';
        ctx.lineWidth = 4.2;
        ctx.lineCap = 'round';
        ctx.beginPath();
        ctx.moveTo(243, 354);
        ctx.quadraticCurveTo(256, 366, 269, 354);
        ctx.stroke();

        // Smooth Bezier-curved dark charcoal-brown straight bangs (ZERO jagged triangles!)
        ctx.fillStyle = '#282220';
        ctx.beginPath();
        ctx.moveTo(0, 0);
        ctx.lineTo(512, 0);
        ctx.lineTo(512, 255);
        ctx.quadraticCurveTo(465, 252, 442, 224);
        ctx.quadraticCurveTo(418, 228, 396, 212);
        ctx.quadraticCurveTo(366, 224, 336, 214);
        ctx.quadraticCurveTo(300, 222, 256, 218);
        ctx.quadraticCurveTo(212, 222, 176, 214);
        ctx.quadraticCurveTo(146, 224, 116, 212);
        ctx.quadraticCurveTo(94,  228, 70,  224);
        ctx.quadraticCurveTo(47,  252, 0,   255);
        ctx.closePath();
        ctx.fill();

        // Soft curved glossy hair highlight band
        ctx.strokeStyle = 'rgba(255,245,235,0.16)';
        ctx.lineWidth = 14;
        ctx.lineCap = 'round';
        ctx.beginPath();
        ctx.moveTo(100, 168);
        ctx.quadraticCurveTo(256, 152, 412, 168);
        ctx.stroke();

        // Soft bangs shadow right under fringe on forehead
        ctx.fillStyle = 'rgba(130,85,65,0.14)';
        ctx.fillRect(72, 214, 368, 12);

        ctx.restore();

        const tex = new THREE.CanvasTexture(c);
        tex.encoding = THREE.sRGBEncoding;
        tex.anisotropy = 4;
        return tex;
    }

    function createCurvedFaceMesh(faceTex) {
        // Gently domed Nendoroid faceplate with STRICT 1:1 planar UVs -> ZERO distortion!
        const geo = new THREE.PlaneGeometry(0.62, 0.62, 24, 24);
        const pos = geo.attributes.position;
        for (let i = 0; i < pos.count; i++) {
            const x = pos.getX(i), y = pos.getY(i);
            const r = Math.min(1.0, Math.hypot(x, y) / 0.31);
            const z = 0.135 * Math.cos(r * Math.PI * 0.5);
            pos.setZ(i, z);
        }
        geo.computeVertexNormals();
        return new THREE.Mesh(
            geo,
            new THREE.MeshStandardMaterial({
                map: faceTex,
                transparent: true,
                alphaTest: 0.15,
                roughness: 0.78
            })
        );
    }

    function makeContactShadowMesh(radius = 0.34) {
        const c = document.createElement('canvas');
        c.width = 64; c.height = 64;
        const ctx = c.getContext('2d');
        const g = ctx.createRadialGradient(32, 32, 4, 32, 32, 30);
        g.addColorStop(0, 'rgba(38,24,12,0.42)');
        g.addColorStop(0.65, 'rgba(38,24,12,0.18)');
        g.addColorStop(1, 'rgba(38,24,12,0.0)');
        ctx.fillStyle = g;
        ctx.fillRect(0, 0, 64, 64);
        const tex = new THREE.CanvasTexture(c);
        const mesh = new THREE.Mesh(
            new THREE.CircleGeometry(radius, 20),
            new THREE.MeshBasicMaterial({ map: tex, transparent: true, depthWrite: false })
        );
        mesh.rotation.x = -Math.PI / 2;
        mesh.position.y = 0.015;
        return mesh;
    }

    function mountLoadedGuguModel(model, proceduralBody) {
        const wrapper = new THREE.Group();
        model.traverse((o) => {
            if (o.isMesh) {
                /* Disable heavy 50k-tri shadow pass on sculpted FBX; soft contact shadow disc handles grounding */
                o.castShadow = false;
                o.receiveShadow = false;
                const mats = Array.isArray(o.material) ? o.material : [o.material];
                mats.forEach((m) => {
                    if (!m) return;
                    if (m.map) m.map.encoding = THREE.sRGBEncoding;
                    // Soften harsh C4D Phong specular so model blends into our matte Japanese house
                    if (typeof m.shininess === 'number') m.shininess = Math.min(m.shininess, 18);
                    if (m.specular && m.specular.isColor) m.specular.multiplyScalar(0.25);
                    if (typeof m.roughness === 'number') m.roughness = Math.max(m.roughness, 0.65);
                    m.needsUpdate = true;
                });
            }
        });

        // Normalize bounding box to smol 0.86 height standing cleanly at y=0
        const box = new THREE.Box3().setFromObject(model);
        const size = box.getSize(new THREE.Vector3());
        const targetH = 0.86;
        const scale = targetH / (size.y || Math.max(size.x, size.z) || 1);
        model.scale.setScalar(scale);

        const box2 = new THREE.Box3().setFromObject(model);
        const center = box2.getCenter(new THREE.Vector3());
        model.position.set(-center.x, -box2.min.y, -center.z);
        wrapper.add(model);
        wrapper.add(makeContactShadowMesh(0.34));

        proceduralBody.visible = false;
        mMouseBody.add(wrapper);
        console.info('[Gugu Model Loaded] original size:', size.x.toFixed(2), size.y.toFixed(2), size.z.toFixed(2), 'scale:', scale.toFixed(4));
    }

    function loadTexturedGugu(Loader, path, modelFromAsset) {
        return new Promise((resolve, reject) => {
            const manager = new THREE.LoadingManager();
            let model;
            let failedAsset;
            manager.onError = (url) => { failedAsset = url; };
            // The model callback can run before its embedded images finish decoding.
            manager.onLoad = () => {
                if (failedAsset) reject(new Error('Could not load a Gugu model resource.'));
                else resolve(model);
            };
            new Loader(manager).load(path, (asset) => {
                model = modelFromAsset(asset);
            }, undefined, reject);
        });
    }

    async function loadGuguModel(proceduralBody) {
        const loadingStatus = document.getElementById('guguModelLoading');
        proceduralBody.visible = false;
        if (loadingStatus) loadingStatus.hidden = false;
        try {
            let model;
            if (THREE.FBXLoader) {
                model = await loadTexturedGugu(THREE.FBXLoader, '/gugu.fbx', (asset) => asset)
                    .catch(() => null);
            }
            if (!model && THREE.GLTFLoader) {
                model = await loadTexturedGugu(THREE.GLTFLoader, '/gugu.glb', (asset) => asset.scene);
            }
            if (model) mountLoadedGuguModel(model, proceduralBody);
            else proceduralBody.visible = true;
        } catch (err) {
            proceduralBody.visible = true;
            console.warn('Could not load the textured Gugu model:', err);
        } finally {
            if (loadingStatus) loadingStatus.hidden = true;
        }
    }

    /* -------------------- Faithful 3D Penguin-Hood Chibi ("咕咕嘎嘎") + Imposing Robots -------------------- */
    function buildCharacters() {
        // 1. GUGU-GAGA PENGUIN-HOOD CHIBI GIRL (Smol 0.56x scale for real predator/prey tension!)
        mMouse = new THREE.Group();
        mMouse.add(createContactShadow(0.36));
        mMouseBody = new THREE.Group();
        const proceduralBody = new THREE.Group();
        proceduralBody.scale.setScalar(0.56);

        const hoodMat    = new THREE.MeshStandardMaterial({ color: 0x2b2c30, roughness: 0.78 });
        const bellyMat   = new THREE.MeshStandardMaterial({ color: 0xf4f2ec, roughness: 0.86 });
        const hairMat    = new THREE.MeshStandardMaterial({ color: 0x26201e, roughness: 0.76 });
        const beakMat    = new THREE.MeshStandardMaterial({ color: 0xeb8f24, roughness: 0.54 });
        const footMat    = new THREE.MeshStandardMaterial({ color: 0xe6841c, roughness: 0.58 });
        const metalMat   = new THREE.MeshStandardMaterial({ color: 0xaab4bc, roughness: 0.35, metalness: 0.65 });
        const darkMetal  = new THREE.MeshStandardMaterial({ color: 0x383e45, roughness: 0.45, metalness: 0.45 });
        const clipMat    = new THREE.MeshStandardMaterial({ color: 0x4dbbd4, roughness: 0.38, metalness: 0.25 });
        const whiteMat   = new THREE.MeshBasicMaterial({ color: 0xffffff });
        const pupilMat   = new THREE.MeshBasicMaterial({ color: 0x1b1c20 });

        // --- PENGUIN ONESIE BODY ---
        const torso = new THREE.Mesh(new THREE.SphereGeometry(0.37, 24, 18), hoodMat);
        torso.scale.set(1.0, 1.08, 0.92); torso.position.set(0, 0.41, 0); torso.castShadow = true;
        proceduralBody.add(torso);

        const belly = new THREE.Mesh(new THREE.SphereGeometry(0.32, 22, 16), bellyMat);
        belly.scale.set(0.84, 0.96, 0.62); belly.position.set(0, 0.39, 0.16);
        proceduralBody.add(belly);

        const pTail = new THREE.Mesh(new THREE.ConeGeometry(0.11, 0.24, 12), hoodMat);
        pTail.rotation.x = -Math.PI * 0.68; pTail.position.set(0, 0.22, -0.34);
        proceduralBody.add(pTail);

        [-1, 1].forEach(side => {
            const flipG = new THREE.Group();
            flipG.position.set(side * 0.34, 0.52, 0.02);
            const flip = new THREE.Mesh(new THREE.SphereGeometry(0.22, 16, 12), hoodMat);
            flip.scale.set(0.36, 1.15, 0.62); flip.position.set(side * 0.04, -0.16, 0);
            flip.rotation.z = side * 0.26; flip.castShadow = true;
            flipG.add(flip);
            proceduralBody.add(flipG);
            mFlippers.push(flipG);
        });

        [-0.16, 0.16].forEach(fx => {
            const foot = new THREE.Mesh(new THREE.SphereGeometry(0.14, 14, 10), footMat);
            foot.scale.set(0.95, 0.34, 1.48); foot.position.set(fx, 0.05, 0.10);
            proceduralBody.add(foot);
        });

        // --- METALLIC NECK COLLAR + DIAGONAL CARABINER ---
        const collar = new THREE.Mesh(new THREE.TorusGeometry(0.245, 0.048, 10, 24), darkMetal);
        collar.rotation.x = Math.PI / 2; collar.position.set(0, 0.72, 0.02);
        proceduralBody.add(collar);
        const collarBand = new THREE.Mesh(new THREE.TorusGeometry(0.252, 0.028, 8, 24), metalMat);
        collarBand.rotation.x = Math.PI / 2; collarBand.position.set(0, 0.72, 0.02);
        proceduralBody.add(collarBand);

        const carabiner = new THREE.Group();
        carabiner.position.set(0.06, 0.63, 0.27);
        carabiner.rotation.z = 0.62; carabiner.rotation.x = -0.22;
        const cLoop = new THREE.Mesh(new THREE.TorusGeometry(0.085, 0.024, 8, 18), metalMat);
        cLoop.scale.set(0.65, 1.45, 1.0); carabiner.add(cLoop);
        const cRing = new THREE.Mesh(new THREE.TorusGeometry(0.055, 0.015, 8, 14), metalMat);
        cRing.position.set(-0.07, -0.02, -0.01); carabiner.add(cRing);
        proceduralBody.add(carabiner);

        // --- CHIBI HEAD WITH ZERO-DISTORTION PLANAR-UV CURVED FACEPLATE ---
        mMouseHead = new THREE.Group();
        mMouseHead.position.set(0, 1.07, 0.02);

        // Backing skin hemisphere inside hood so there are zero gaps at side angles
        const headCore = new THREE.Mesh(
            new THREE.SphereGeometry(0.32, 22, 16),
            new THREE.MeshStandardMaterial({ color: 0xf4cfb7, roughness: 0.80 })
        );
        headCore.position.set(0, -0.01, 0.02);
        mMouseHead.add(headCore);

        // Gently domed 1:1 planar-UV faceplate sitting cleanly IN FRONT of hoodShell -> ZERO occlusion or stretching!
        const faceMesh = createCurvedFaceMesh(createGuguFaceTex());
        faceMesh.position.set(0, -0.01, 0.265);
        mMouseHead.add(faceMesh);

        // Soft bob hair tips emerging neatly below hood rim
        [-1, 1].forEach(side => {
            const tip = new THREE.Mesh(new THREE.ConeGeometry(0.062, 0.16, 8), hairMat);
            tip.rotation.z = side * -0.82;
            tip.position.set(side * 0.33, -0.24, 0.05);
            mMouseHead.add(tip);
        });

        // Clean cyan-blue hairclip sitting cleanly on her bangs
        const clip = new THREE.Group();
        clip.position.set(-0.17, 0.10, 0.39);
        clip.rotation.z = 0.34; clip.rotation.y = -0.28;
        clip.add(new THREE.Mesh(new THREE.BoxGeometry(0.032, 0.14, 0.022), clipMat));
        const clipBar2 = new THREE.Mesh(new THREE.BoxGeometry(0.072, 0.026, 0.022), metalMat);
        clipBar2.position.set(-0.03, -0.016, 0.008); clip.add(clipBar2);
        mMouseHead.add(clip);

        // Charcoal-Black Penguin Onesie Hood (shifted cleanly behind faceMesh so face is 100% unobstructed!)
        const hoodShell = new THREE.Mesh(new THREE.SphereGeometry(0.415, 26, 20), hoodMat);
        hoodShell.scale.set(1.03, 1.07, 1.00); hoodShell.position.set(0, 0.03, -0.105); hoodShell.castShadow = true;
        mMouseHead.add(hoodShell);

        const hoodRim = new THREE.Mesh(new THREE.TorusGeometry(0.320, 0.068, 12, 28), hoodMat);
        hoodRim.position.set(0, -0.01, 0.225); hoodRim.scale.set(1.03, 1.02, 0.85);
        mMouseHead.add(hoodRim);

        // Penguin eyes & orange beak on TOP of hood
        const hoodBeak = new THREE.Mesh(new THREE.ConeGeometry(0.115, 0.22, 4), beakMat);
        hoodBeak.rotation.x = Math.PI / 2 + 0.18; hoodBeak.rotation.z = Math.PI / 4;
        hoodBeak.scale.set(1.15, 1.0, 0.55); hoodBeak.position.set(0, 0.28, 0.38); hoodBeak.castShadow = true;
        mMouseHead.add(hoodBeak);

        [-0.145, 0.145].forEach(ex => {
            const hEye = new THREE.Group();
            hEye.position.set(ex, 0.36, 0.28); hEye.rotation.x = -0.58; hEye.rotation.y = ex > 0 ? 0.32 : -0.32;
            const ring = new THREE.Mesh(new THREE.CylinderGeometry(0.068, 0.068, 0.022, 16), whiteMat);
            ring.rotation.x = Math.PI / 2; ring.scale.set(0.85, 1.15, 1); hEye.add(ring);
            const dot = new THREE.Mesh(new THREE.CylinderGeometry(0.034, 0.034, 0.028, 14), pupilMat);
            dot.rotation.x = Math.PI / 2; hEye.add(dot);
            mMouseHead.add(hEye);
        });

        proceduralBody.add(mMouseHead);
        mMouseBody.add(proceduralBody);

        loadGuguModel(proceduralBody);

        // Carried 3D Dried Fish Pack tucked neatly on Gugu's back
        mMouseCheese = createDriedFishMesh();
        mMouseCheese.scale.setScalar(0.88);
        mMouseCheese.position.set(0, 0.42, -0.34);
        mMouseCheese.visible = false;
        mMouseBody.add(mMouseCheese);

        mMouse.add(mMouseBody);

        // Cute Overturned Japanese Celadon Teacup Stealth Cover (scaled to tiny Gugu!)
        mHideCup = new THREE.Group();
        const cupMat = new THREE.MeshStandardMaterial({
            color: 0x73a895, roughness: 0.45, transparent: true, opacity: 0.86, side: THREE.DoubleSide
        });
        const cupRim = new THREE.MeshStandardMaterial({ color: 0xe8d9b8, roughness: 0.7 });
        const cupShell = new THREE.Mesh(new THREE.CylinderGeometry(0.36, 0.48, 0.88, 22, 1, false), cupMat);
        cupShell.position.y = 0.46; cupShell.castShadow = true;
        mHideCup.add(cupShell);
        const cupBaseRing = new THREE.Mesh(new THREE.TorusGeometry(0.35, 0.035, 8, 22), cupRim);
        cupBaseRing.rotation.x = Math.PI / 2; cupBaseRing.position.y = 0.90;
        mHideCup.add(cupBaseRing);
        mHideCup.visible = false;
        mMouse.add(mHideCup);

        mMouseMarker = createOverheadMarker(0xe87b22, 0.78);
        mMouseMarker.position.set(0, 1.15, 0);
        mMouse.add(mMouseMarker);

        mMouse.position.copy(tweens.mouse.cur);
        scene.add(mMouse);

        // 2. KUMO-CAM QUADCOPTER
        mDrone = new THREE.Group();
        mDroneBody = new THREE.Group();
        const shellMat  = new THREE.MeshStandardMaterial({ color: 0xdce4ea, roughness: 0.62, metalness: 0.08 });
        const stripeMat = new THREE.MeshStandardMaterial({ color: 0x3582b8, roughness: 0.6 });
        const carbonMat = new THREE.MeshStandardMaterial({ color: 0x303a42, roughness: 0.65, metalness: 0.2 });
        const guardMat  = new THREE.MeshStandardMaterial({ color: 0x647785, roughness: 0.6 });
        const bladeMat  = new THREE.MeshBasicMaterial({ color: 0x263238, transparent: true, opacity: 0.65 });

        const core = new THREE.Mesh(new THREE.BoxGeometry(0.42, 0.16, 0.56), shellMat);
        core.castShadow = true; mDroneBody.add(core);
        const topStripe = new THREE.Mesh(new THREE.BoxGeometry(0.32, 0.06, 0.42), stripeMat);
        topStripe.position.y = 0.10; mDroneBody.add(topStripe);
        const gimbal = new THREE.Mesh(new THREE.BoxGeometry(0.20, 0.16, 0.16), carbonMat);
        gimbal.position.set(0, -0.08, 0.27); mDroneBody.add(gimbal);

        mDroneLens = new THREE.Mesh(new THREE.CylinderGeometry(0.06, 0.06, 0.06, 14), new THREE.MeshBasicMaterial({ color: 0x5ae0d8 }));
        mDroneLens.rotation.x = Math.PI / 2; mDroneLens.position.set(0, -0.09, 0.35); mDroneBody.add(mDroneLens);

        [Math.PI / 4, 3 * Math.PI / 4, -Math.PI / 4, -3 * Math.PI / 4].forEach((ang) => {
            const ax = Math.cos(ang) * 0.44, az = Math.sin(ang) * 0.44;
            const arm = new THREE.Mesh(new THREE.BoxGeometry(0.07, 0.05, 0.56), carbonMat);
            arm.position.set(ax * 0.55, 0.01, az * 0.55); arm.rotation.y = Math.atan2(ax, az); mDroneBody.add(arm);
            const hub = new THREE.Mesh(new THREE.CylinderGeometry(0.055, 0.06, 0.12, 12), carbonMat);
            hub.position.set(ax, 0.04, az); mDroneBody.add(hub);
            const guard = new THREE.Mesh(new THREE.TorusGeometry(0.22, 0.025, 8, 20), guardMat);
            guard.rotation.x = Math.PI / 2; guard.position.set(ax, 0.06, az); mDroneBody.add(guard);
            const rotor = new THREE.Mesh(new THREE.BoxGeometry(0.36, 0.015, 0.055), bladeMat);
            rotor.position.set(ax, 0.11, az); mDroneBody.add(rotor);
            mDroneRotors.push(rotor);
        });

        mDroneCone = new THREE.Mesh(
            new THREE.ConeGeometry(0.85, 1.85, 22, 1, true),
            new THREE.MeshBasicMaterial({ color: 0x26bfa8, transparent: true, opacity: 0.11, side: THREE.DoubleSide, depthWrite: false })
        );
        mDroneCone.position.set(0, -1.02, 0.15); mDroneBody.add(mDroneCone);

        mDroneStunRing = new THREE.Mesh(new THREE.TorusGeometry(0.45, 0.038, 8, 20), new THREE.MeshBasicMaterial({ color: 0xe6b422 }));
        mDroneStunRing.rotation.x = Math.PI / 2; mDroneStunRing.position.set(0, 0.34, 0); mDroneStunRing.visible = false;
        mDroneBody.add(mDroneStunRing);

        mDroneBody.scale.setScalar(1.22);
        mDrone.add(mDroneBody);
        mDroneMarker = createOverheadMarker(0x2d8bc9, 0.92);
        mDroneMarker.position.set(0, 0.88, 0); mDrone.add(mDroneMarker);
        mDrone.position.copy(tweens.drone.cur); scene.add(mDrone);

        // 3. MARU-BOT ROOMBA (Imposing 1.28x scale — genuinely intimidating next to smol Gugu!)
        mRoomba = new THREE.Group();
        mRoomba.scale.setScalar(1.28);
        mRoomba.add(createContactShadow(0.76));
        const rRim = new THREE.Mesh(new THREE.CylinderGeometry(0.64, 0.66, 0.22, 28), new THREE.MeshStandardMaterial({ color: 0x3b4d54, roughness: 0.72 }));
        rRim.position.y = 0.13; rRim.castShadow = true; rRim.receiveShadow = true; mRoomba.add(rRim);
        const rTop = new THREE.Mesh(new THREE.CylinderGeometry(0.54, 0.56, 0.08, 26), new THREE.MeshStandardMaterial({ color: 0x57ad9e, roughness: 0.65 }));
        rTop.position.y = 0.26; mRoomba.add(rTop);
        const rCap = new THREE.Mesh(new THREE.CylinderGeometry(0.32, 0.34, 0.05, 22), new THREE.MeshStandardMaterial({ color: 0xe3eeec, roughness: 0.68 }));
        rCap.position.y = 0.31; mRoomba.add(rCap);
        const bumper = new THREE.Mesh(new THREE.BoxGeometry(0.48, 0.14, 0.12), new THREE.MeshStandardMaterial({ color: 0x243136, roughness: 0.65 }));
        bumper.position.set(0, 0.14, 0.60); mRoomba.add(bumper);

        mRoombaLed = new THREE.Mesh(new THREE.CylinderGeometry(0.10, 0.10, 0.07, 16), new THREE.MeshBasicMaterial({ color: 0x2ecc71 }));
        mRoombaLed.position.set(0, 0.33, 0.16); mRoomba.add(mRoombaLed);
        mRoombaStunFluff = new THREE.Mesh(new THREE.DodecahedronGeometry(0.30, 0), new THREE.MeshStandardMaterial({ color: 0xf2ece1, roughness: 0.96 }));
        mRoombaStunFluff.position.set(0.16, 0.50, 0); mRoombaStunFluff.visible = false; mRoomba.add(mRoombaStunFluff);

        mRoombaMarker = createOverheadMarker(0x259985, 0.95);
        mRoombaMarker.position.set(0, 1.12, 0); mRoomba.add(mRoombaMarker);
        mRoomba.position.copy(tweens.roomba.cur); scene.add(mRoomba);
    }

    function createDriedFishMesh() {
        // Adorable 3D Japanese Dried Fish Bundle (Niboshi / 小鱼干束) tied with twine!
        const g = new THREE.Group();
        const fishBackMat  = new THREE.MeshStandardMaterial({ color: 0x7d98b0, roughness: 0.52, metalness: 0.22 });
        const fishBellyMat = new THREE.MeshStandardMaterial({ color: 0xdcc59a, roughness: 0.65 });
        const twineMat     = new THREE.MeshStandardMaterial({ color: 0xc9523b, roughness: 0.85 });
        const eyeMat       = new THREE.MeshBasicMaterial({ color: 0x1b1e22 });

        function makeOneFish(ox, oy, oz, ry) {
            const fg = new THREE.Group();
            fg.position.set(ox, oy, oz);
            fg.rotation.y = ry;
            const body = new THREE.Mesh(new THREE.SphereGeometry(0.11, 14, 10), fishBackMat);
            body.scale.set(2.35, 0.65, 0.82);
            body.castShadow = true;
            fg.add(body);
            const belly = new THREE.Mesh(new THREE.SphereGeometry(0.09, 12, 8), fishBellyMat);
            belly.scale.set(2.0, 0.55, 0.72);
            belly.position.set(0.0, -0.025, 0.01);
            fg.add(belly);
            // Forked fish tail fin
            const tail = new THREE.Mesh(new THREE.ConeGeometry(0.10, 0.18, 4), fishBackMat);
            tail.rotation.z = -Math.PI / 2;
            tail.scale.set(1.1, 1.0, 0.35);
            tail.position.set(-0.27, 0, 0);
            fg.add(tail);
            // Cute tiny eyes on both sides
            [-0.06, 0.06].forEach(ez => {
                const eye = new THREE.Mesh(new THREE.SphereGeometry(0.018, 8, 8), eyeMat);
                eye.position.set(0.17, 0.015, ez);
                fg.add(eye);
            });
            return fg;
        }

        // Stack 3 cute dried fish in a tidy tied bundle
        g.add(makeOneFish(0, 0.00,  0.10,  0.08));
        g.add(makeOneFish(0, 0.00, -0.10, -0.08));
        g.add(makeOneFish(0, 0.11,  0.00,  0.02));

        // Red-twine bundle band wrapping the middle
        const band = new THREE.Mesh(new THREE.TorusGeometry(0.16, 0.026, 8, 18), twineMat);
        band.rotation.y = Math.PI / 2;
        band.position.set(0.02, 0.04, 0);
        g.add(band);

        g.scale.setScalar(1.08);
        return g;
    }

    function createChipsBagMesh() {
        // Cute 3D Puffed Japanese Potato Chips Snack Bag (脆脆薯片袋)
        const g = new THREE.Group();
        const bagMat   = new THREE.MeshStandardMaterial({ color: 0xd9533c, roughness: 0.55 });
        const crimpMat = new THREE.MeshStandardMaterial({ color: 0xe6a832, roughness: 0.48, metalness: 0.15 });
        const chipMat  = new THREE.MeshStandardMaterial({ color: 0xf2c94c, roughness: 0.72 });

        // Puffed snack pillow body
        const pillow = new THREE.Mesh(new THREE.SphereGeometry(0.24, 16, 14), bagMat);
        pillow.scale.set(0.95, 1.25, 0.58);
        pillow.castShadow = true;
        g.add(pillow);

        // Top & bottom crimped foil seal strips
        [0.29, -0.29].forEach(cy => {
            const strip = new THREE.Mesh(new THREE.BoxGeometry(0.42, 0.06, 0.04), crimpMat);
            strip.position.y = cy;
            g.add(strip);
        });

        // Golden diagonal stripe & wavy potato chip emblem on front & back
        const stripe = new THREE.Mesh(new THREE.BoxGeometry(0.46, 0.09, 0.28), crimpMat);
        stripe.position.set(0, -0.02, 0);
        g.add(stripe);
        [0.145, -0.145].forEach(cz => {
            const badge = new THREE.Mesh(new THREE.CylinderGeometry(0.115, 0.115, 0.024, 16), chipMat);
            badge.rotation.x = Math.PI / 2;
            badge.scale.set(1.22, 0.85, 1);
            badge.position.set(0, 0.02, cz);
            g.add(badge);
        });

        g.rotation.x = -0.15;
        return g;
    }

    function createPaperclipMesh() {
        // Recognizable elongated bent steel Paperclip (回形针)
        const g = new THREE.Group();
        const pts = [
            new THREE.Vector3(-0.07, -0.12, 0),
            new THREE.Vector3(-0.07,  0.14, 0),
            new THREE.Vector3(-0.04,  0.22, 0),
            new THREE.Vector3( 0.04,  0.22, 0),
            new THREE.Vector3( 0.07,  0.14, 0),
            new THREE.Vector3( 0.07, -0.16, 0),
            new THREE.Vector3( 0.03, -0.25, 0),
            new THREE.Vector3(-0.06, -0.25, 0),
            new THREE.Vector3(-0.11, -0.16, 0),
            new THREE.Vector3(-0.11,  0.19, 0),
            new THREE.Vector3(-0.05,  0.28, 0),
            new THREE.Vector3( 0.06,  0.28, 0),
            new THREE.Vector3( 0.11,  0.19, 0),
            new THREE.Vector3( 0.11, -0.08, 0)
        ];
        const curve = new THREE.CatmullRomCurve3(pts, false, 'catmullrom', 0.35);
        const wireMat = new THREE.MeshStandardMaterial({ color: 0xbcc8d2, metalness: 0.72, roughness: 0.24 });
        const mesh = new THREE.Mesh(new THREE.TubeGeometry(curve, 44, 0.022, 8, false), wireMat);
        mesh.castShadow = true;
        g.add(mesh);
        g.rotation.set(0.35, 0.2, 0.42);
        g.scale.setScalar(1.18);
        return g;
    }

    function createRubberBandMesh() {
        // Recognizable thin wavy Elastic Rubber Band (橡皮筋)
        const g = new THREE.Group();
        const pts = [];
        const N = 24;
        for (let i = 0; i < N; i++) {
            const a = (i / N) * Math.PI * 2;
            const rx = 0.27 + Math.sin(a * 2.0) * 0.035;
            const rz = 0.17 + Math.cos(a * 3.0) * 0.025;
            const ry = Math.sin(a * 2.0 + 0.6) * 0.045;
            pts.push(new THREE.Vector3(Math.cos(a) * rx, ry, Math.sin(a) * rz));
        }
        const curve = new THREE.CatmullRomCurve3(pts, true);
        const mat = new THREE.MeshStandardMaterial({ color: 0xde6f54, roughness: 0.80, metalness: 0.02 });
        const band = new THREE.Mesh(new THREE.TubeGeometry(curve, 40, 0.022, 8, true), mat);
        band.castShadow = true;
        g.add(band);
        g.rotation.set(0.45, 0.25, 0.20);
        g.scale.setScalar(1.08);
        return g;
    }

    function createCottonTuftMesh() {
        // Recognizable soft fluffy Cotton Tuft (蓬松棉花团)
        const g = new THREE.Group();
        const mat = new THREE.MeshStandardMaterial({ color: 0xfbf7ef, roughness: 0.98 });
        const puffs = [
            [ 0.00,  0.03,  0.00, 0.16],
            [-0.12, -0.01,  0.05, 0.13],
            [ 0.13,  0.00,  0.04, 0.13],
            [ 0.02,  0.11, -0.04, 0.12],
            [-0.08,  0.08, -0.07, 0.11],
            [ 0.09, -0.04, -0.09, 0.11],
            [-0.03, -0.05,  0.11, 0.10]
        ];
        puffs.forEach(([x, y, z, r]) => {
            const m = new THREE.Mesh(new THREE.SphereGeometry(r, 12, 10), mat);
            m.position.set(x, y, z);
            m.castShadow = true;
            g.add(m);
        });
        g.scale.setScalar(1.12);
        return g;
    }

    function createFoilScrapMesh() {
        // Recognizable twisted Shiny Candy Foil Wrapper (糖果锡纸包装)
        const g = new THREE.Group();
        const foilMat   = new THREE.MeshStandardMaterial({ color: 0xd6e6f2, metalness: 0.78, roughness: 0.22 });
        const stripeMat = new THREE.MeshStandardMaterial({ color: 0x5ca4d6, metalness: 0.55, roughness: 0.30 });

        // Crinkled center candy wrapper body
        const center = new THREE.Mesh(new THREE.CylinderGeometry(0.11, 0.11, 0.26, 7), foilMat);
        center.rotation.z = Math.PI / 2;
        center.scale.set(1.0, 1.0, 0.75);
        center.castShadow = true;
        g.add(center);

        const stripe = new THREE.Mesh(new THREE.CylinderGeometry(0.116, 0.116, 0.08, 7), stripeMat);
        stripe.rotation.z = Math.PI / 2;
        stripe.scale.set(1.0, 1.0, 0.76);
        g.add(stripe);

        // Two twisted fan-shaped foil wrapper tails on left & right
        [-1, 1].forEach(side => {
            const tail = new THREE.Mesh(new THREE.ConeGeometry(0.12, 0.18, 5), foilMat);
            tail.rotation.z = side * Math.PI / 2;
            tail.scale.set(1.0, 1.0, 0.42);
            tail.position.set(side * 0.20, 0, 0);
            tail.castShadow = true;
            g.add(tail);
        });

        g.rotation.set(0.30, 0.40, 0.18);
        g.scale.setScalar(1.15);
        return g;
    }

    function createWorldItemMesh(id) {
        const wrap = new THREE.Group();
        let inner;
        if (id === 'dried_fish') inner = createDriedFishMesh();
        else if (id === 'potato_chips') inner = createChipsBagMesh();
        else if (id === 'foil_scrap') inner = createFoilScrapMesh();
        else if (id === 'cotton_tuft') inner = createCottonTuftMesh();
        else if (id === 'paperclip') inner = createPaperclipMesh();
        else inner = createRubberBandMesh();
        wrap.add(inner);
        return wrap;
    }

    /* -------------------- Camera, Events & Multi-Waypoint Pathing -------------------- */
    function updateCameraPos() {
        const x = camCur.tx + camCur.radius * Math.sin(camCur.phi) * Math.sin(camCur.theta);
        const y = camCur.ty + camCur.radius * Math.cos(camCur.phi);
        const z = camCur.tz + camCur.radius * Math.sin(camCur.phi) * Math.cos(camCur.theta);
        camera.position.set(x, y, z);
        camera.lookAt(camCur.tx, camCur.ty, camCur.tz);
    }

    function applyCameraGoalForState(instant = false) {
        const pose = (camMode === 'follow' && currentState && ROOM_CAM_PRESETS[currentState.mouse_at])
            ? ROOM_CAM_PRESETS[currentState.mouse_at]
            : overviewPose;
        Object.assign(camGoal, pose);
        if (instant) {
            Object.assign(camCur, pose);
            if (camera) updateCameraPos();
        }
    }

    function buildMousePath(prevRoom, nextRoom, destVec) {
        // 1. Follow the curved translucent Shortcut Pipe when moving Tatami <-> Kitchen!
        if (prevRoom === 'tatami_floor' && nextRoom === 'kitchen_floor') {
            return {
                pts: [
                    new THREE.Vector3(2.45, 0.14, 2.10),
                    new THREE.Vector3(4.35, 0.14, 2.05),
                    new THREE.Vector3(5.15, 0.14, 1.75),
                    new THREE.Vector3(5.20, 0.14, 0.25),
                    destVec
                ],
                dur: 1.05,
                hop: false
            };
        }
        if (prevRoom === 'kitchen_floor' && nextRoom === 'tatami_floor') {
            return {
                pts: [
                    new THREE.Vector3(5.20, 0.14, 0.25),
                    new THREE.Vector3(5.15, 0.14, 1.75),
                    new THREE.Vector3(4.35, 0.14, 2.05),
                    new THREE.Vector3(2.45, 0.14, 2.10),
                    destVec
                ],
                dur: 1.05,
                hop: false
            };
        }
        // 2. Follow the wooden Den Ladder when moving Gugu's Den <-> Tatami Floor!
        if (prevRoom === 'gugu_den' && nextRoom === 'tatami_floor') {
            return {
                pts: [
                    new THREE.Vector3(-1.35, -2.00, 2.30),
                    new THREE.Vector3(-1.35,  0.10, 2.30),
                    destVec
                ],
                dur: 0.85,
                hop: false
            };
        }
        if (prevRoom === 'tatami_floor' && nextRoom === 'gugu_den') {
            return {
                pts: [
                    new THREE.Vector3(-1.35,  0.10, 2.30),
                    new THREE.Vector3(-1.35, -2.00, 2.30),
                    destVec
                ],
                dur: 0.85,
                hop: false
            };
        }
        return { pts: [destVec], dur: 0.62, hop: true };
    }

    function bindInputEvents() {
        const dom = renderer.domElement;
        dom.addEventListener('pointerdown', (e) => {
            isDragging = true; dragMoved = false;
            lastMouse = { x: e.clientX, y: e.clientY };
        });
        window.addEventListener('pointermove', (e) => {
            if (!isDragging || !active) return;
            const dx = e.clientX - lastMouse.x, dy = e.clientY - lastMouse.y;
            if (Math.abs(dx) + Math.abs(dy) > 3) dragMoved = true;
            camGoal.theta = Math.max(-0.95, Math.min(1.15, camGoal.theta - dx * 0.0065));
            camGoal.phi   = Math.max(0.42,  Math.min(1.30, camGoal.phi   - dy * 0.0055));
            camCur.theta = camGoal.theta; camCur.phi = camGoal.phi;
            lastMouse = { x: e.clientX, y: e.clientY };
            updateCameraPos();
        });
        window.addEventListener('pointerup', () => { isDragging = false; });
        dom.addEventListener('wheel', (e) => {
            if (!active) return;
            e.preventDefault();
            camGoal.radius = Math.max(8.5, Math.min(28.0, camGoal.radius + e.deltaY * 0.01));
        }, { passive: false });

        dom.addEventListener('click', (e) => {
            if (dragMoved || !active || !onRoomClickCb) return;
            const rect = dom.getBoundingClientRect();
            pointer.x = ((e.clientX - rect.left) / rect.width) * 2 - 1;
            pointer.y = -((e.clientY - rect.top) / rect.height) * 2 + 1;
            raycaster.setFromCamera(pointer, camera);
            const hits = raycaster.intersectObjects(Object.values(roomFloorMeshes));
            if (hits.length > 0 && hits[0].object.userData.roomId) {
                onRoomClickCb(hits[0].object.userData.roomId);
            }
        });

        window.addEventListener('resize', resize);
    }

    function resize() {
        if (!initialized || !containerEl) return;
        viewW = containerEl.clientWidth || 1200;
        viewH = containerEl.clientHeight || 680;
        camera.aspect = viewW / viewH;
        camera.updateProjectionMatrix();
        renderer.setSize(viewW, viewH);
    }

    function updateGateVisual(gateObj, status) {
        if (status === 'open') {
            gateObj.targetY = 1.68; gateObj.panel.visible = false;
            gateObj.ledMat.color.setHex(0x2ecc71);
        } else if (status === 'jammed_open') {
            gateObj.targetY = 1.68; gateObj.panel.visible = false;
            gateObj.ledMat.color.setHex(0xf39c12);
        } else if (status === 'jammed_closed' || status === 'jammed') {
            gateObj.targetY = 0.60; gateObj.panel.visible = true;
            gateObj.panelMat.color.setHex(0xd9761c); gateObj.panelMat.opacity = 0.88;
            gateObj.ledMat.color.setHex(0xf39c12);
        } else {
            gateObj.targetY = 0.60; gateObj.panel.visible = true;
            gateObj.panelMat.color.setHex(0xc94f40); gateObj.panelMat.opacity = 0.80;
            gateObj.ledMat.color.setHex(0xe74c3c);
        }
    }

    let firstSync = true;
    let lastMouseRoom = null;
    function syncState(s) {
        currentState = s;
        if (!initialized) return;

        const prevRoom = lastMouseRoom;
        const roomChanged = (prevRoom !== s.mouse_at);
        lastMouseRoom = s.mouse_at;
        if (firstSync || (camMode === 'follow' && roomChanged)) {
            applyCameraGoalForState(firstSync);
        }

        const mp = NODE_POS[s.mouse_at], dp = NODE_POS[s.drone_at], rp = NODE_POS[s.roomba_at];
        const mx = mp.x - (s.mouse_at === 'gugu_den' ? 0.10 : 0.72);
        const mz = mp.z + (s.mouse_at === 'gugu_den' ? 0.65 : 0.35);
        const mDest = new THREE.Vector3(mx, mp.y + 0.05, mz);

        if (firstSync || !roomChanged) {
            setTweenPath(tweens.mouse, [mDest], 0.62, true, firstSync);
        } else {
            const pathInfo = buildMousePath(prevRoom, s.mouse_at, mDest);
            setTweenPath(tweens.mouse, pathInfo.pts, pathInfo.dur, pathInfo.hop, false);
        }
        if (s.turn === 0) tweens.mouse.targetFacing = 0;

        setTweenPath(tweens.drone,  [new THREE.Vector3(dp.x + 0.90, dp.y + 1.55, dp.z - 0.10)], 0.72, false, firstSync);
        setTweenPath(tweens.roomba, [new THREE.Vector3(rp.x + 0.20, rp.y + 0.04, rp.z + 0.45)], 0.65, false, firstSync);
        firstSync = false;

        // Dried Fish Pack & Teacup Stealth Cover
        const hasFish = s.inventory.some(it => it.id === 'dried_fish');
        mMouseCheese.visible = hasFish;
        const hidden = (s.mouse_hidden === true || s.mouse_hidden === 'true');
        mHideCup.visible = hidden;
        mMouseBody.position.y = hidden ? -0.04 : 0.0;
        mMouseHead.rotation.x = hidden ? 0.18 : 0.0;

        const hubOff = (s.hub_status === 'offline');
        mDroneStunRing.visible = s.drone_stun > 0;
        mDroneLens.material.color.setHex((s.drone_stun > 0 || hubOff) ? 0xe6b422 : 0x5ae0d8);
        mDroneCone.visible = (s.drone_stun === 0 && !hubOff);
        mRoombaStunFluff.visible = s.roomba_stun > 0;
        mRoombaLed.material.color.setHex((s.roomba_stun > 0 || hubOff) ? 0xe74c3c : 0x2ecc71);

        updateGateVisual(gateG1, s.gate_g1);
        updateGateVisual(gateG2, s.gate_g2);
        const hubOn = s.hub_status === 'online';
        hubLedMesh.material.color.setHex(hubOn ? 0x2ecc71 : 0xe74c3c);
        hubLight.color.setHex(hubOn ? 0x2ecc71 : 0xe74c3c);
        hubLever.rotation.z = hubOn ? -0.45 : 0.55;

        burrowCheeseMesh.visible = s.delivered.includes('dried_fish');
        burrowSeedMesh.visible = s.delivered.includes('potato_chips');

        refreshRoomHighlights();

        const activeIds = new Set();
        const roomCounts = {};
        s.items.forEach(it => {
            activeIds.add(it.id);
            const idx = (roomCounts[it.room] = (roomCounts[it.room] || 0) + 1) - 1;
            let mesh = worldItemMeshes[it.id];
            if (!mesh) {
                mesh = createWorldItemMesh(it.id);
                scene.add(mesh);
                worldItemMeshes[it.id] = mesh;
            }
            const p = NODE_POS[it.room];
            mesh.visible = true;
            mesh.position.set(p.x + 1.05 - idx * 0.78, p.y + 0.38, p.z - 0.15);
            mesh.userData.baseY = p.y + 0.38;
        });
        for (const [id, mesh] of Object.entries(worldItemMeshes)) {
            if (!activeIds.has(id)) mesh.visible = false;
        }
    }

    function shortestAngleLerp(cur, target, alpha) {
        let diff = ((target - cur + Math.PI) % (2 * Math.PI)) - Math.PI;
        if (diff < -Math.PI) diff += 2 * Math.PI;
        return cur + diff * alpha;
    }

    function projectPoint(x, y, z) {
        _projVec.set(x, y, z).project(camera);
        return { x: (_projVec.x * 0.5 + 0.5) * viewW, y: (-_projVec.y * 0.5 + 0.5) * viewH, visible: _projVec.z < 1 };
    }

    function animate() {
        requestAnimationFrame(animate);
        if (!active || paused || document.hidden) return;

        const now = performance.now() * 0.001;

        // 1. Gugu-Gaga Penguin (multi-waypoint pipe/ladder pathing + cute penguin waddle & flipper flap!)
        {
            const tw = tweens.mouse;
            let waddle = 0;
            if (tw.moving) {
                const raw = Math.min(1, (now - tw.t0) / tw.dur);
                const e = easeInOutCubic(raw);
                const pos = samplePolyline(tw, e);
                tw.cur.copy(pos);
                const hop = tw.hopMode ? Math.abs(Math.sin(raw * Math.PI * 3)) * 0.16 : 0;
                waddle = Math.sin(raw * Math.PI * 6) * 0.18;
                mMouse.position.set(pos.x, pos.y + hop, pos.z);
                if (raw >= 1) tw.moving = false;
            } else {
                mMouse.position.copy(tw.cur);
                waddle = Math.sin(now * 2.2) * 0.03;
            }
            tw.facing = shortestAngleLerp(tw.facing, tw.targetFacing, 0.20);
            mMouseBody.rotation.y = tw.facing;
            mMouseBody.rotation.z = waddle;

            // Adorable penguin flipper flap while walking / gentle idle sway
            const flap = tw.moving ? Math.sin(now * 16.0) * 0.32 : Math.sin(now * 2.4) * 0.06;
            if (mFlippers.length === 2) {
                mFlippers[0].rotation.z =  flap;
                mFlippers[1].rotation.z = -flap;
            }

            mMouseMarker.position.y = (mHideCup.visible ? 1.18 : 1.12) + Math.sin(now * 3.4) * 0.05;
            mMouseMarker.rotation.y = now * 1.4;
        }

        // 2. Maru-Bot Roomba
        {
            const tw = tweens.roomba;
            if (tw.moving) {
                const raw = Math.min(1, (now - tw.t0) / tw.dur);
                tw.cur.copy(samplePolyline(tw, easeInOutCubic(raw)));
                if (raw >= 1) tw.moving = false;
            }
            mRoomba.position.copy(tw.cur);
            tw.facing = shortestAngleLerp(tw.facing, tw.targetFacing, 0.14);
            mRoomba.rotation.y = tw.facing;
            mRoombaMarker.position.y = 1.12 + Math.sin(now * 3.1 + 1.2) * 0.06;
            mRoombaMarker.rotation.y = now * 1.4;
        }

        // 3. Kumo-Cam Quadcopter
        {
            const tw = tweens.drone;
            let bankX = 0, bankZ = 0;
            if (tw.moving) {
                const raw = Math.min(1, (now - tw.t0) / tw.dur);
                const prev = tw.cur.clone();
                tw.cur.copy(samplePolyline(tw, easeInOutCubic(raw)));
                bankX = Math.max(-0.22, Math.min(0.22, (tw.cur.z - prev.z) * 1.4));
                bankZ = Math.max(-0.22, Math.min(0.22, -(tw.cur.x - prev.x) * 1.4));
                if (raw >= 1) tw.moving = false;
            }
            mDrone.position.set(tw.cur.x, tw.cur.y + Math.sin(now * 3.0) * 0.09, tw.cur.z);
            mDroneBody.rotation.x += (bankX - mDroneBody.rotation.x) * 0.18;
            mDroneBody.rotation.z += (bankZ - mDroneBody.rotation.z) * 0.18;
            mDroneRotors.forEach((r, i) => { r.rotation.y += (i % 2 === 0 ? 0.55 : -0.55); });
            if (mDroneStunRing.visible) mDroneStunRing.rotation.z += 0.09;
            mDroneMarker.position.y = 0.72 + Math.sin(now * 3.2 + 2.4) * 0.06;
            mDroneMarker.rotation.y = now * 1.4;
        }

        gateG1.panel.position.y += (gateG1.targetY - gateG1.panel.position.y) * 0.14;
        gateG2.panel.position.y += (gateG2.targetY - gateG2.panel.position.y) * 0.14;

        for (const mesh of Object.values(worldItemMeshes)) {
            if (mesh.visible) {
                mesh.rotation.y = now * 1.05;
                mesh.position.y = (mesh.userData.baseY || 0.38) + Math.sin(now * 2.5 + mesh.position.x) * 0.055;
            }
        }

        if (!isDragging) {
            const k = 0.085;
            camCur.tx     += (camGoal.tx     - camCur.tx)     * k;
            camCur.ty     += (camGoal.ty     - camCur.ty)     * k;
            camCur.tz     += (camGoal.tz     - camCur.tz)     * k;
            camCur.theta  += (camGoal.theta  - camCur.theta)  * k;
            camCur.phi    += (camGoal.phi    - camCur.phi)    * k;
            camCur.radius += (camGoal.radius - camCur.radius) * k;
            updateCameraPos();
        }

        renderer.render(scene, camera);

        // Emit world-space 2D coordinates for pickup cards right beside 3D items (zero allocations)
        if (onProjectCb && currentState) {
            const anchors = {};
            for (const [id, mesh] of Object.entries(worldItemMeshes)) {
                if (mesh.visible) {
                    anchors[id] = projectPoint(mesh.position.x, mesh.position.y + 0.45, mesh.position.z);
                }
            }
            const bp = NODE_POS.gugu_den;
            anchors['__burrow__'] = projectPoint(bp.x + 0.85, bp.y + 0.75, bp.z);
            onProjectCb(anchors, viewW, viewH);
        }
    }

    function refreshRoomHighlights() {
        if (!currentState) return;
        const exitRooms = new Set(currentState.exits.map(ex => ex.to));
        for (const id of Object.keys(NODE_POS)) {
            const ring = roomHighlightRings[id];
            if (ring) {
                if (id === previewRoomId) {
                    ring.material.color.setHex(0xffc107); ring.material.opacity = 1.0;
                } else if (id === currentState.mouse_at) {
                    ring.material.color.setHex(0xd97324); ring.material.opacity = 0.95;
                } else if (exitRooms.has(id)) {
                    ring.material.color.setHex(0x2a8f7f); ring.material.opacity = 0.60;
                } else {
                    ring.material.opacity = 0.0;
                }
            }
        }
    }

    function setPreviewRoom(roomId) { previewRoomId = roomId; refreshRoomHighlights(); }
    function setPaused(p) { paused = !!p; if (!paused && initialized && renderer && scene && camera) renderer.render(scene, camera); }
    function setCameraMode(mode) { camMode = (mode === 'overview') ? 'overview' : 'follow'; applyCameraGoalForState(false); return camMode; }
    function getCameraMode() { return camMode; }
    function resetCamera() { applyCameraGoalForState(false); }

    function init(container, onRoomClick, onProject) {
        if (typeof THREE === 'undefined') return false;
        containerEl = container;
        onRoomClickCb = onRoomClick;
        onProjectCb = onProject || null;
        try {
            scene = new THREE.Scene();
            scene.background = new THREE.Color(0xe6d9c1);
            scene.fog = new THREE.Fog(0xe6d9c1, 32, 60);

            viewW = container.clientWidth || 1200;
            viewH = container.clientHeight || 680;
            camera = new THREE.PerspectiveCamera(35, viewW / viewH, 0.5, 90);
            updateCameraPos();

            renderer = new THREE.WebGLRenderer({ antialias: true, alpha: false, powerPreference: 'high-performance' });
            renderer.setPixelRatio(Math.min(window.devicePixelRatio || 1, 1.25));
            renderer.setSize(viewW, viewH);
            renderer.outputEncoding = THREE.sRGBEncoding;
            renderer.toneMapping = THREE.ACESFilmicToneMapping;
            renderer.toneMappingExposure = 0.90;
            renderer.shadowMap.enabled = true;
            renderer.shadowMap.type = THREE.PCFShadowMap;
            container.innerHTML = '';
            container.appendChild(renderer.domElement);

            scene.add(new THREE.HemisphereLight(0xf6ead4, 0x7a5c40, 0.55));
            const sun = new THREE.DirectionalLight(0xffe7be, 0.72);
            sun.position.set(10.0, 16.5, 10.5);
            sun.castShadow = true;
            sun.shadow.mapSize.width = 1024; sun.shadow.mapSize.height = 1024;
            sun.shadow.camera.near = 2; sun.shadow.camera.far = 42;
            sun.shadow.camera.left = -11.5; sun.shadow.camera.right = 11.5;
            sun.shadow.camera.top = 9.0; sun.shadow.camera.bottom = -9.0;
            sun.shadow.bias = -0.0005;
            scene.add(sun);

            raycaster = new THREE.Raycaster();
            pointer = new THREE.Vector2();

            buildHouse();
            buildCharacters();
            bindInputEvents();

            initialized = true;
            animate();
            if (currentState) syncState(currentState);
            return true;
        } catch (err) {
            console.warn('3D Diorama init error:', err);
            return false;
        }
    }

    return { init, syncState, resetCamera, resize, setCameraMode, getCameraMode, setPreviewRoom, setPaused };
})();
