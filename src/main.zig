const std = @import("std");
const rl = @import("raylib");

const Vec2 = rl.Vector2;

inline fn fastRand() u64 {
    var x = prngState;
    x ^= x << 13;
    x ^= x >> 7;
    x ^= x << 17;
    prngState = x;
    return x;
}

inline fn fastBool() bool {
    return (fastRand() & 1) == 1;
}

inline fn fastFloat() f32 {
    return @as(f32, @floatFromInt(fastRand() & 0xFFFFFF)) / 16777215.0;
}

const ElementType = enum(u8) {
    empty,
    wall,
    sand,
    smoke,
    water,
    acid,
    stone,
    wood,
    lava,
    fire,
    glass,
};

const ElementProperties = struct {
    color: rl.Color = .blank,
    density: f32 = 1.0,
    isFluid: bool = false,
    isCorrosive: bool = false,
    isStatic: bool = false,
    resistsCorrosion: bool = false,
    gravity: f32 = 1.0,
    heat: f32 = 0.0,
    flammability: f32 = 0.0,
    burnsInto: ElementType = .fire,
    meltsInto: ElementType = .empty,
    meltChance: f32 = 0.0,
    decayChance: f32 = 0.0,
};

const Props = blk: {
    var p = std.EnumArray(ElementType, ElementProperties).initUndefined();
    for (std.meta.fields(ElementType)) |field| {
        const elem: ElementType = @field(ElementType, field.name);
        const prop: ElementProperties = switch (elem) {
            ElementType.empty => ElementProperties{ .density = 0.0, .gravity = 0.0 },
            ElementType.wall => ElementProperties{ .color = .dark_brown, .density = 100.0, .isStatic = true },

            ElementType.sand => ElementProperties{
                .color = .gold,
                .density = 10.0,
                .meltsInto = .glass,
                .meltChance = 0.15,
            },

            ElementType.smoke => ElementProperties{
                .color = .light_gray,
                .density = 0.5,
                .isFluid = true,
                .gravity = -1.0,
                .resistsCorrosion = true,
                .decayChance = 0.02,
                .burnsInto = .empty,
            },

            ElementType.water => ElementProperties{
                .color = .sky_blue,
                .density = 5.0,
                .isFluid = true,
            },
            ElementType.acid => ElementProperties{
                .color = .green,
                .density = 4.0,
                .isFluid = true,
                .isCorrosive = true,
                .resistsCorrosion = true,
            },

            ElementType.stone => ElementProperties{
                .color = .dark_gray,
                .density = 100.0,
                .resistsCorrosion = true,
                .isStatic = false,
            },

            ElementType.wood => ElementProperties{
                .color = .brown,
                .density = 20.0,
                .isStatic = true,
                .flammability = 0.05,
                .burnsInto = .fire,
            },

            ElementType.lava => ElementProperties{
                .color = .orange,
                .density = 50.0,
                .isFluid = true,
                .heat = 10.0,
            },

            ElementType.fire => ElementProperties{
                .color = .red,
                .density = 0.1,
                .gravity = -1.0,
                .isFluid = true,
                .heat = 10.0,
                .decayChance = 0.10,
                .burnsInto = .smoke,
            },

            ElementType.glass => ElementProperties{
                .color = rl.Color.init(187, 249, 255, 255),
                .density = 60.0,
                .isStatic = false,
                .resistsCorrosion = true,
                .meltsInto = .empty,
            },
        };
        p.set(elem, prop);
    }

    break :blk p;
};

const TargetFrameRate: i32 = 240;
var imageBuffer: []rl.Color = undefined;
var grid: []ElementType = undefined;
var lastUpdated: []usize = undefined;
var currentSimStep: usize = 0;

const screenWidth: i32 = 1511;
const screenHeight: i32 = 1283;
const gridScale: i32 = 4;

const rows: usize = @divTrunc(screenHeight, gridScale);
const cols: usize = @divTrunc(screenWidth, gridScale);
const totalCells: usize = rows * cols;
const SEED = 1234;
const simulationSteps = 10;
var prngState: u64 = SEED;

pub fn main() anyerror!void {
    var arena = std.heap.ArenaAllocator.init(std.heap.c_allocator);
    defer arena.deinit();
    const allocator = arena.allocator();

    grid = try allocator.alloc(ElementType, totalCells);
    @memset(grid, .empty);
    imageBuffer = try allocator.alloc(rl.Color, totalCells);
    @memset(imageBuffer, .blank);
    lastUpdated = try allocator.alloc(usize, totalCells);
    @memset(lastUpdated, 0);

    rl.setConfigFlags(.{ .window_resizable = true });
    rl.initWindow(screenWidth, screenHeight, "raylib-zig [core] example - basic window");
    defer rl.closeWindow();

    rl.setTargetFPS(TargetFrameRate);
    rl.setWindowPosition(-393, -1311);
    rl.setExitKey(.q);

    const img = rl.Image{
        .data = @ptrCast(imageBuffer.ptr),
        .width = @intCast(cols),
        .height = @intCast(rows),
        .mipmaps = 1,
        .format = .uncompressed_r8g8b8a8,
    };
    const texture = try rl.loadTextureFromImage(img);
    defer rl.unloadTexture(texture);

    initBorder();

    var selectedType: ElementType = .sand;

    while (!rl.windowShouldClose()) {
        handleInput(&selectedType);
        handleMouse(selectedType);

        for (0..simulationSteps) |_| {
            updateGrid();
        }
        renderGridToBuffer();

        rl.updateTexture(texture, imageBuffer.ptr);

        rl.beginDrawing();
        defer rl.endDrawing();
        rl.clearBackground(rl.Color.ray_white);

        const destRect = rl.Rectangle{ .x = 0, .y = 0, .width = @floatFromInt(screenWidth), .height = @floatFromInt(screenHeight) };
        const srcRect = rl.Rectangle{ .x = 0, .y = 0, .width = @floatFromInt(cols), .height = @floatFromInt(rows) };
        rl.drawTexturePro(texture, srcRect, destRect, .{ .x = 0, .y = 0 }, 0.0, rl.Color.white);

        rl.drawFPS(10, 10);
        var buffer: [64]u8 = undefined;
        const text = try std.fmt.bufPrintZ(&buffer, "Selected: {s}", .{@tagName(selectedType)});
        rl.drawText(text, 10, 30, 20, rl.Color.gray);
    }
}

fn initBorder() void {
    for (0..rows) |r| {
        for (0..cols) |c| {
            if (r == 0 or r == rows - 1 or c == 0 or c == cols - 1) {
                grid[r * cols + c] = .wall;
            }
        }
    }
}

inline fn handleMouse(selected: ElementType) void {
    if (rl.isMouseButtonDown(.left) or rl.isMouseButtonDown(.right)) {
        const mouse = rl.getMousePosition();
        const c = @divTrunc(@as(i32, @intFromFloat(mouse.x)), gridScale);
        const r = @divTrunc(@as(i32, @intFromFloat(mouse.y)), gridScale);

        const radius = 3;

        if (c >= radius and c < cols - radius and r >= radius and r < rows - radius) {
            var dy: i32 = -radius;
            while (dy <= radius) : (dy += 1) {
                var dx: i32 = -radius;
                while (dx <= radius) : (dx += 1) {
                    if (dx * dx + dy * dy <= radius * radius) {
                        const targetR = @as(usize, @intCast(r + dy));
                        const targetC = @as(usize, @intCast(c + dx));
                        const ind = targetR * cols + targetC;

                        if (rl.isMouseButtonDown(.left)) {
                            if (grid[ind] == .empty or selected == .wall) grid[ind] = selected;
                        } else {
                            grid[ind] = .empty;
                        }
                    }
                }
            }
        }
    }
}

pub fn handleInput(selectedType: *ElementType) void {
    switch (rl.getKeyPressed()) {
        .one => selectedType.* = .sand,
        .two => selectedType.* = .smoke,
        .three => selectedType.* = .water,
        .four => selectedType.* = .wall,
        .five => selectedType.* = .acid,
        .six => selectedType.* = .wood,
        .seven => selectedType.* = .fire,
        .eight => selectedType.* = .lava,
        .nine => selectedType.* = .stone,
        .zero => selectedType.* = .glass,
        .r => {
            @memset(grid, .empty);
            initBorder();
        },
        else => {},
    }
}

fn renderGridToBuffer() void {
    var i: usize = 0;
    while (i < totalCells) : (i += 1) {
        var color = Props.get(grid[i]).color;
        if (grid[i] == .fire) {
            color.g = if (fastBool()) 100 else 0;
        }
        imageBuffer[i] = color;
    }
}

fn updateGrid() void {
    currentSimStep +%= 1;

    var r: usize = rows - 2;
    while (r > 0) : (r -= 1) {
        const rtl = fastBool();

        var c: usize = 1;
        while (c < cols - 1) : (c += 1) {
            const col = if (rtl) (cols - 1) - c else c;
            const ind = r * cols + col;

            if (grid[ind] == .empty) continue;
            if (lastUpdated[ind] == currentSimStep) continue;

            const curType = grid[ind];
            const props = Props.get(curType);
            if (props.isStatic) continue;

            if (props.decayChance > 0) {
                if (fastFloat() < props.decayChance) {
                    grid[ind] = props.burnsInto;
                    continue;
                }
            }

            if (props.heat > 0) {
                const neighborOffsets = [_][2]isize{ .{ 0, 1 }, .{ 0, -1 }, .{ 1, 0 }, .{ -1, 0 } };

                for (neighborOffsets) |offset| {
                    const nx = @as(isize, @intCast(col)) + offset[0];
                    const ny = @as(isize, @intCast(r)) + offset[1];

                    if (nx >= 0 and nx < cols and ny >= 0 and ny < rows) {
                        const nIdx = @as(usize, @intCast(ny)) * cols + @as(usize, @intCast(nx));
                        const nType = grid[nIdx];

                        if (nType == .empty) continue;

                        // Interaction: Lava + Water = Stone
                        if (curType == .lava and nType == .water) {
                            grid[ind] = .stone;
                            grid[nIdx] = .smoke;
                            lastUpdated[ind] = currentSimStep;
                            lastUpdated[nIdx] = currentSimStep;
                            break;
                        }

                        const nProps = Props.get(nType);

                        // Interaction: Flammability
                        if (nProps.flammability > 0) {
                            if (fastFloat() < nProps.flammability) {
                                grid[nIdx] = nProps.burnsInto;
                                lastUpdated[nIdx] = currentSimStep;
                            }
                        }

                        // Interaction: Melting (Sand -> Glass)
                        if (nProps.meltsInto != .empty) {
                            if (fastFloat() < nProps.meltChance) {
                                grid[nIdx] = nProps.meltsInto;
                                lastUpdated[nIdx] = currentSimStep;

                                // FIXED: Lava cools down sometimes when melting things
                                // This stops "Infinite Lava" behavior
                                if (curType == .lava and fastFloat() < 0.2) {
                                    grid[ind] = .stone;
                                    lastUpdated[ind] = currentSimStep;
                                    break;
                                }
                            }
                        }
                    }
                }

                if (grid[ind] != curType) continue;
            }

            const gravityDir: isize = @intFromFloat(props.gravity);
            const nextRowInd = @as(isize, @intCast(ind)) + (gravityDir * @as(isize, @intCast(cols)));

            if (nextRowInd < 0 or nextRowInd >= totalCells) continue;
            const belowInd = @as(usize, @intCast(nextRowInd));

            if (tryInteract(ind, belowInd, props)) continue;

            const dir: isize = if (fastBool()) 1 else -1;
            const belowA = @as(usize, @intCast(nextRowInd + dir));
            const belowB = @as(usize, @intCast(nextRowInd - dir));

            if (tryInteract(ind, belowA, props)) continue;
            if (tryInteract(ind, belowB, props)) continue;

            if (props.isFluid) {
                const sideA = @as(usize, @intCast(@as(isize, @intCast(ind)) + dir));
                const sideB = @as(usize, @intCast(@as(isize, @intCast(ind)) - dir));
                if (tryInteract(ind, sideA, props)) continue;
                if (tryInteract(ind, sideB, props)) continue;
            }
        }
    }
}

inline fn tryInteract(curInd: usize, nxtInd: usize, curProps: ElementProperties) bool {
    const nxtType = grid[nxtInd];
    const nxtProps = Props.get(nxtType);

    if (curProps.isCorrosive) {
        if (nxtType != .empty and nxtType != grid[curInd] and !nxtProps.resistsCorrosion) {
            if (fastFloat() < 0.2) {
                grid[curInd] = .smoke;
                grid[nxtInd] = .empty;
                lastUpdated[curInd] = currentSimStep;
            } else {
                grid[nxtInd] = .empty;
                grid[curInd] = .empty;
            }
            return true;
        }
    }

    if (nxtType == .empty or curProps.density > nxtProps.density) {
        if (nxtProps.isStatic) return false;

        grid[nxtInd] = grid[curInd];
        grid[curInd] = nxtType;

        lastUpdated[nxtInd] = currentSimStep;
        if (nxtType != .empty) lastUpdated[curInd] = currentSimStep;
        return true;
    }

    return false;
}
