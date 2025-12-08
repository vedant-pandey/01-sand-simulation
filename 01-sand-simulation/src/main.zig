const std = @import("std");
const rl = @import("raylib");

const Vec2 = rl.Vector2;
const Vec3 = rl.Vector3;

var screenWidth: i32 = 1511;
var screenHeight: i32 = 1283;
var gridWidth: i32 = 10;
var gridHeight: i32 = 10;
var gridSpacingX: i32 = 0;
var gridSpacingY: i32 = 0;
var cellStepX: i32 = undefined;
var cellStepY: i32 = undefined;

var rows: isize = undefined;
var cols: isize = undefined;
const SEED = 1234;
const simulationSteps = 8;

fn resetBuffer(allocator: std.mem.Allocator) !void {
    std.debug.print("Resizing buffer from {} to {}\n", .{ drawBuffer.items.len, rows * cols });
    drawBuffer.clearRetainingCapacity();
    try drawBuffer.resize(allocator, @intCast(rows * cols));
    @memset(drawBuffer.items, .empty);

    shadowBuffer.clearRetainingCapacity();
    try shadowBuffer.resize(allocator, @intCast(rows * cols));
    @memset(shadowBuffer.items, .empty);

    std.debug.print("Buffer resized {}\n", .{drawBuffer.items.len});
    var row: isize = 0;
    while (row < rows) : (row += 1) {
        var col: isize = 0;
        while (col < cols) : (col += 1) {
            if (row == 0 or row == rows - 1 or col == 0 or col == cols - 1) {
                drawBuffer.items[getInd(row, col)] = .stone;
            }
            const rect = rl.Rectangle{
                .x = @as(f32, @floatFromInt(col * cellStepX)),
                .y = @as(f32, @floatFromInt(row * cellStepY)),
                .width = @floatFromInt(gridWidth),
                .height = @floatFromInt(gridHeight),
            };

            const ind = getInd(row, col);
            const color: rl.Color = PropertyMap.get(drawBuffer.items[ind]).color;

            rl.drawRectangleRec(rect, color);
        }
    }
}

var GlobalForce = Vec2.init(0, 0);

pub fn interactBetween(f: Vec2, s: Vec2) bool {
    const first = getAtV(&shadowBuffer, f);
    const second = getAtV(&shadowBuffer, s);

    const fp = PropertyMap.get(first.*);
    const sp = PropertyMap.get(second.*);

    // try corrosion
    if (fp.isCorrosive and first != second and second.* != .empty and !sp.resistsCorrosion) {
        var k = ElementType.empty;
        if (rand.float(f32) <= 0.25) {
            k = .smoke;
            setAtV(&shadowBuffer, s, .empty);
        }
        setAtV(&shadowBuffer, f, k);
        return true;
    }

    if (fp.density > sp.density) {
        if (fp.isCorrosive and second.* != .empty) {
            var k = ElementType.empty;
            if (rand.float(f32) <= 0.25) {
                k = .smoke;
                setAtV(&shadowBuffer, s, .empty);
            }
            setAtV(&shadowBuffer, f, k);
            return true;
        }

        swap(&shadowBuffer, f, s);
        return true;
    }
    return false;
}

inline fn moveCell(row: isize, col: isize) void {
    const cur = Vec2{ .x = @floatFromInt(col), .y = @floatFromInt(row) };

    const element = getAtV(&drawBuffer, cur);
    const prop = PropertyMap.get(element.*);

    if (prop.isStatic or element.* == .empty) return;

    const verticalDir = GlobalForce.scale(prop.gravityScale);

    var nextCoor = cur.add(verticalDir);
    if (isValidV(nextCoor)) {
        if (interactBetween(cur, nextCoor)) return;
    }

    const goRight = rand.boolean();
    const side1: f32 = if (goRight) 1.0 else -1.0;
    const side2: f32 = if (goRight) -1.0 else 1.0;

    nextCoor = cur.add(verticalDir);
    nextCoor.x += side1;
    if (isValidV(nextCoor)) {
        if (interactBetween(cur, nextCoor)) return;
    }

    nextCoor = cur.add(verticalDir);
    nextCoor.x += side2;
    if (isValidV(nextCoor)) {
        if (interactBetween(cur, nextCoor)) return;
    }

    if (prop.isFluid) {
        nextCoor = cur;
        nextCoor.x += side1;
        if (isValidV(nextCoor)) {
            if (interactBetween(cur, nextCoor)) return;
        }

        nextCoor = cur;
        nextCoor.x += side2;
        if (isValidV(nextCoor)) {
            if (interactBetween(cur, nextCoor)) return;
        }
    }
}

const ElementType = enum(u8) {
    empty,
    wall,
    sand,
    smoke,
    water,
    acid,
    stone,
    // lava,
    // fire,

    const Self = @This();
    pub fn canInteract(self: Self, other: Self) bool {
        const p1 = PropertyMap.get(self);
        const p2 = PropertyMap.get(other);
        return (p1.density > p2.density);
    }
};

const ElementProperties = struct {
    color: rl.Color = .blank,
    density: f32 = 1.0,
    isFluid: bool = false,
    isCorrosive: bool = false,
    isStatic: bool = false,
    resistsCorrosion: bool = false,
    gravityScale: f32 = 1.0,
};

const PropertyMap = blk: {
    var p = std.EnumArray(ElementType, ElementProperties).initUndefined();
    for (std.meta.fields(ElementType)) |field| {
        const elem: ElementType = @field(ElementType, field.name);
        const prop: ElementProperties = switch (elem) {
            ElementType.empty => ElementProperties{ .density = 0.0, .gravityScale = 0.0 },
            ElementType.wall => ElementProperties{ .color = .dark_brown, .density = 40.0, .isStatic = true },
            ElementType.sand => ElementProperties{ .color = .gold, .density = 10.0 },
            ElementType.smoke => ElementProperties{ .color = .light_gray, .density = 0.5, .isFluid = true, .gravityScale = -1.0 },
            ElementType.water => ElementProperties{ .color = .sky_blue, .density = 5.0, .isFluid = true },
            ElementType.acid => ElementProperties{ .color = .green, .density = 4.0, .isFluid = true, .isCorrosive = true, .resistsCorrosion = true },
            ElementType.stone => ElementProperties{ .color = .black, .density = 120.0, .resistsCorrosion = true, .isStatic = true },
        };
        p.set(elem, prop);
    }

    break :blk p;
};

var drawBuffer: std.ArrayList(ElementType) = undefined;
var shadowBuffer: std.ArrayList(ElementType) = undefined;
const TargetFrameRate: i32 = 240;
var rand: std.Random = undefined;

pub fn main() anyerror!void {
    var prng = std.Random.DefaultPrng.init(SEED);
    rand = prng.random();
    var arena = std.heap.ArenaAllocator.init(std.heap.c_allocator);
    defer arena.deinit();
    const allocator = arena.allocator();

    rl.setConfigFlags(.{ .window_resizable = true });
    rl.initWindow(screenWidth, screenHeight, "raylib-zig [core] example - basic window");
    defer rl.closeWindow();

    rl.setTargetFPS(TargetFrameRate);
    rl.setWindowPosition(-393, -1311);
    rl.setExitKey(.q);

    cellStepX = gridWidth + gridSpacingX;
    cellStepY = gridHeight + gridSpacingY;

    rows = @divTrunc(screenHeight, cellStepY);
    cols = @divTrunc(screenWidth, cellStepX);
    drawBuffer = try std.ArrayList(ElementType).initCapacity(allocator, @intCast(rows * cols));
    for (0..@intCast(rows * cols)) |_| {
        try drawBuffer.append(allocator, .empty);
    }
    shadowBuffer = try drawBuffer.clone(allocator);
    defer drawBuffer.deinit(allocator);
    defer shadowBuffer.deinit(allocator);

    try resetBuffer(allocator);

    var timeAccumulator: f32 = 0.0;
    const updateRate: f32 = 1.0 / @as(f32, @floatFromInt(TargetFrameRate));

    var selectedType: ElementType = .sand;

    // INFO: Directions of the plane are positive in downward direction
    // const gravity = Vec2{ .x = 0, .y = 9.8 };
    // FIXME: Gravity 1 for sim
    const gravity = Vec2{ .x = 0, .y = 1 };
    // TODO: Move this to particle level for accuracy
    GlobalForce = GlobalForce.add(gravity);

    var row: isize = 0;
    while (!rl.windowShouldClose()) {
        rl.beginDrawing();
        defer rl.endDrawing();
        rl.clearBackground(.white);

        if (rl.isWindowResized()) {
            screenHeight = rl.getScreenHeight();
            screenWidth = rl.getScreenWidth();
            rows = @divTrunc(screenHeight, cellStepY);
            cols = @divTrunc(screenWidth, cellStepX);

            try resetBuffer(allocator);
        }

        const mouseVec = rl.getMousePosition();

        switch (rl.getKeyPressed()) {
            .one => {
                selectedType = .sand;
            },
            .two => {
                selectedType = .smoke;
            },
            .three => {
                selectedType = .water;
            },
            .four => {
                selectedType = .wall;
            },
            .five => {
                selectedType = .acid;
            },
            .r => {
                try resetBuffer(allocator);
            },
            else => {},
        }

        row = 0;
        while (row < rows) : (row += 1) {
            var col: isize = 0;
            while (col < cols) : (col += 1) {
                const rect = rl.Rectangle{
                    .x = @as(f32, @floatFromInt(col * cellStepX)),
                    .y = @as(f32, @floatFromInt(row * cellStepY)),
                    .width = @floatFromInt(gridWidth),
                    .height = @floatFromInt(gridHeight),
                };

                if (rl.isMouseButtonDown(.left) and rl.checkCollisionPointRec(mouseVec, rect)) {
                    if (drawBuffer.items[getInd(row, col)] == .empty) {
                        drawBuffer.items[getInd(row, col)] = selectedType;
                    }
                }
                if (rl.isMouseButtonPressed(.right) and rl.checkCollisionPointRec(mouseVec, rect)) {
                    if (drawBuffer.items[getInd(row, col)] != .empty) {
                        drawBuffer.items[getInd(row, col)] = .empty;
                    }
                }

                const ind = getInd(row, col);
                const color: rl.Color = PropertyMap.get(drawBuffer.items[ind]).color;

                rl.drawRectangleRec(rect, color);
            }
        }

        const t = rl.getFrameTime();
        timeAccumulator += t;
        std.debug.print("{}\n", .{t});

        if (timeAccumulator > updateRate) {
            @memcpy(shadowBuffer.items, drawBuffer.items);

            for (0..simulationSteps) |_| {
                row = rows - 1;
                while (row >= 0) : (row -= 1) {
                    var col: isize = 0;
                    while (col < cols) : (col += 1) {
                        moveCell(row, col);
                    }
                }
            }

            timeAccumulator -= updateRate;
            @memcpy(drawBuffer.items, shadowBuffer.items);
        }
        rl.drawFPS(10, 10);
    }
}

inline fn getInd(row: isize, col: isize) usize {
    return @intCast(row * cols + col);
}

inline fn getIndV(coor: Vec2) usize {
    return @intFromFloat(coor.y * @as(f32, @floatFromInt(cols)) + coor.x);
}

inline fn isValidV(coor: Vec2) bool {
    return coor.x >= 0 and coor.x < @as(f32, @floatFromInt(cols)) and coor.y >= 0 and coor.y < @as(f32, @floatFromInt(rows));
}

pub fn getAtV(self: *const std.ArrayList(ElementType), coor: Vec2) *ElementType {
    return &self.items[getIndV(coor)];
}
pub fn setAtV(self: *std.ArrayList(ElementType), coor: Vec2, attributes: ElementType) void {
    self.items[getIndV(coor)] = attributes;
}

pub fn swap(self: *std.ArrayList(ElementType), f: Vec2, s: Vec2) void {
    const temp = getAtV(self, f).*;
    setAtV(self, f, getAtV(self, s).*);
    setAtV(self, s, temp);
}
