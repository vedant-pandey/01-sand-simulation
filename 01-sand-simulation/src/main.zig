const std = @import("std");
const rl = @import("raylib");

const Vec2 = rl.Vector2;
const Vec3 = rl.Vector3;

var screenWidth: i32 = 1511;
var screenHeight: i32 = 1283;
var gridWidth: i32 = 5;
var gridHeight: i32 = 5;
var gridSpacingX: i32 = 0;
var gridSpacingY: i32 = 0;
var cellStepX: i32 = undefined;
var cellStepY: i32 = undefined;

var rows: isize = undefined;
var cols: isize = undefined;
const SEED = 1234;

fn resizeBuffer(drawBuffer: *std.ArrayList(Element), shadowBuffer: *std.ArrayList(Element), allocator: std.mem.Allocator) !void {
    std.debug.print("Resizing buffer from {} to {}\n", .{ drawBuffer.items.len, rows * cols });
    drawBuffer.clearRetainingCapacity();
    try drawBuffer.resize(allocator, @intCast(rows * cols));
    @memset(drawBuffer.items, .{});

    shadowBuffer.clearRetainingCapacity();
    try shadowBuffer.resize(allocator, @intCast(rows * cols));
    @memset(shadowBuffer.items, .{});

    std.debug.print("Buffer resized {}\n", .{drawBuffer.items.len});
}

const Element = struct {
    type: CellType = .empty,
    allowedDir: u8 = 0,
    color: rl.Color = .white,

    const Self = @This();

    pub fn updateAttrib(self: *Self, cellType: CellType) void {
        self.* = switch (cellType) {
            .empty => .{},
            .sand => .{
                .allowedDir = @intFromEnum(Direction.bottom) | @intFromEnum(Direction.bottom_left) | @intFromEnum(Direction.bottom_right),
                .color = rl.Color.brown,
            },
            .smoke => .{
                .allowedDir = @intFromEnum(Direction.top) | @intFromEnum(Direction.top_left) | @intFromEnum(Direction.top_right) | @intFromEnum(Direction.left) | @intFromEnum(Direction.right),
                .color = rl.Color.dark_gray,
            },
            .wall => .{
                .color = rl.Color.black,
            },
            .water => .{
                .allowedDir = @intFromEnum(Direction.bottom) | @intFromEnum(Direction.bottom_left) | @intFromEnum(Direction.bottom_right) | @intFromEnum(Direction.left) | @intFromEnum(Direction.right),
                .color = rl.Color.blue,
            },
            .acid => .{
                .allowedDir = @intFromEnum(Direction.bottom) | @intFromEnum(Direction.bottom_left) | @intFromEnum(Direction.bottom_right) | @intFromEnum(Direction.left) | @intFromEnum(Direction.right),
                .color = rl.Color.green,
            },
        };
        self.type = cellType;
    }

    pub fn canInteract(self: *Self, other: *Self) bool {
        return switch (self.type) {
            .empty => false,
            .sand => switch (other.type) {
                .smoke, .water, .empty => true,
                else => false,
            },
            .smoke => switch (other.type) {
                .water, .empty => true,
                else => false,
            },
            .wall => false,
            .water => switch (other.type) {
                .empty, .acid => true,
                else => false,
            },
            .acid => switch (other.type) {
                .acid => false,
                .sand, .smoke, .water, .empty, .wall => true,
            },
        };
    }

    pub fn isInteractive(self: *Self) bool {
        return switch (self.type) {
            .water, .sand, .smoke, .acid => true,
            .empty, .wall => false,
        };
    }
};

const Direction = enum(u8) {
    top = 0b00000001,
    top_left = 0b00000010,
    top_right = 0b10000000,
    bottom = 0b00010000,
    bottom_left = 0b00001000,
    bottom_right = 0b00100000,
    left = 0b00000100,
    right = 0b01000000,

    pub fn nextV(self: @This(), vec: Vec2) Vec2 {
        return switch (self) {
            .top => vec.add(.{ .x = -1, .y = 0 }),
            .top_left => vec.add(.{ .x = -1, .y = -1 }),
            .top_right => vec.add(.{ .x = -1, .y = 1 }),
            .bottom_left => vec.add(.{ .x = 1, .y = -1 }),
            .bottom => vec.add(.{ .x = 1, .y = 0 }),
            .bottom_right => vec.add(.{ .x = 1, .y = 1 }),
            .right => vec.add(.{ .x = 0, .y = 1 }),
            .left => vec.add(.{ .x = 0, .y = -1 }),
        };
    }
};

var DirList = [_]Direction{
    .top,
    .top_left,
    .top_right,
    .bottom,
    .bottom_left,
    .bottom_right,
    .left,
    .right,
};

inline fn getInd(row: isize, col: isize) usize {
    return @intCast(row * cols + col);
}

inline fn getIndV(coor: Vec2) usize {
    return @intFromFloat(coor.x * @as(f32, @floatFromInt(cols)) + coor.y);
}

inline fn isValidV(shadowBuffer: *const std.ArrayList(Element), coor: Vec2) bool {
    return coor.x >= 0 and coor.y >= 0 and getIndV(coor) < shadowBuffer.items.len and shadowBuffer.items[getIndV(coor)].type != .wall;
}

pub fn getAtV(self: *const std.ArrayList(Element), coor: Vec2) *Element {
    return &self.items[getIndV(coor)];
}
pub fn setAtV(self: *std.ArrayList(Element), coor: Vec2, attributes: Element) void {
    self.items[getIndV(coor)] = attributes;
}

pub fn swap(self: *std.ArrayList(Element), f: Vec2, s: Vec2) void {
    const temp = getAtV(self, f).*;
    setAtV(self, f, getAtV(self, s).*);
    setAtV(self, s, temp);
}

pub fn interactBetween(shadowBuffer: *std.ArrayList(Element), f: Vec2, s: Vec2, rand: std.Random) void {
    const first = getAtV(shadowBuffer, f);
    const second = getAtV(shadowBuffer, s);

    switch (first.type) {
        .empty, .wall => {},
        .sand => {
            switch (second.type) {
                .wall => {
                    // if wall on left then bottom left blocked and vice versa
                },
                .sand, .acid => {},
                .empty, .smoke, .water => {
                    // swap
                    swap(shadowBuffer, f, s);
                },
            }
        },
        .smoke => {
            switch (second.type) {
                .wall => {
                    // if wall on left then bottom left blocked and vice versa
                },
                .sand, .smoke => {
                    // do nothing
                },
                .empty, .water, .acid => {
                    swap(shadowBuffer, f, s);
                },
            }
        },
        .water => {
            switch (second.type) {
                .wall => {
                    // if wall on left then bottom left blocked and vice versa
                },
                .sand, .smoke, .water, .acid => {
                    // do nothing
                },
                .empty => {
                    swap(shadowBuffer, f, s);
                    //swap
                },
            }
        },
        .acid => {
            switch (second.type) {
                .acid => {
                    // if wall on left then bottom left blocked and vice versa
                },
                .empty, .smoke => {
                    swap(shadowBuffer, f, s);
                },
                .sand, .water, .wall => {
                    var k = Element{};
                    k.updateAttrib(.smoke);
                    if (rand.float(f32) <= 0.25) {
                        setAtV(shadowBuffer, s, .{});
                    }
                    setAtV(shadowBuffer, f, k);
                },
            }
        },
    }
}

inline fn moveCell(drawBuffer: *const std.ArrayList(Element), shadowBuffer: *std.ArrayList(Element), rand: std.Random, row: isize, col: isize) void {
    const cur = Vec2{ .x = @floatFromInt(row), .y = @floatFromInt(col) };
    var nextCoor: Vec2 = undefined;
    const element = getAtV(drawBuffer, cur);

    if (!element.isInteractive()) return;

    rand.shuffle(Direction, &DirList);
    nextCoor = Direction.bottom.nextV(cur);
    if (element.allowedDir & @intFromEnum(Direction.bottom) != 0 and isValidV(shadowBuffer, nextCoor) and element.canInteract(getAtV(shadowBuffer, nextCoor))) {
        interactBetween(shadowBuffer, cur, nextCoor, rand);
        return;
    }

    nextCoor = Direction.top.nextV(cur);
    if (element.allowedDir & @intFromEnum(Direction.top) != 0 and isValidV(shadowBuffer, nextCoor) and element.canInteract(getAtV(shadowBuffer, nextCoor))) {
        interactBetween(shadowBuffer, cur, nextCoor, rand);
        return;
    }

    inline for (DirList) |aim| {
        nextCoor = aim.nextV(cur);

        if ((element.allowedDir & @intFromEnum(aim)) != 0 and isValidV(shadowBuffer, nextCoor) and element.canInteract(getAtV(shadowBuffer, nextCoor))) {
            swap(shadowBuffer, cur, nextCoor);
            return;
        }
    }
}

const CellType = enum(u8) {
    empty,
    wall,
    sand,
    smoke,
    water,
    // lava,
    acid,
    // fire,
};

pub fn main() anyerror!void {
    var prng = std.Random.DefaultPrng.init(SEED);
    const rand = prng.random();
    var arena = std.heap.ArenaAllocator.init(std.heap.c_allocator);
    defer arena.deinit();
    const allocator = arena.allocator();

    rl.setConfigFlags(.{ .window_resizable = true });
    rl.initWindow(screenWidth, screenHeight, "raylib-zig [core] example - basic window");
    defer rl.closeWindow();

    const frameRate: i32 = 240;

    rl.setTargetFPS(frameRate);
    rl.setWindowPosition(-393, -1311);
    rl.setExitKey(.q);

    cellStepX = gridWidth + gridSpacingX;
    cellStepY = gridHeight + gridSpacingY;

    rows = @divTrunc(screenHeight, cellStepY);
    cols = @divTrunc(screenWidth, cellStepX);
    var drawBuffer = try std.ArrayList(Element).initCapacity(allocator, @intCast(rows * cols));
    for (0..@intCast(rows * cols)) |_| {
        try drawBuffer.append(allocator, .{});
    }
    defer drawBuffer.deinit(allocator);
    var shadowBuffer = try drawBuffer.clone(allocator);
    defer shadowBuffer.deinit(allocator);

    try resizeBuffer(&drawBuffer, &shadowBuffer, allocator);

    var timeAccumulator: f32 = 0.0;
    const updateRate: f32 = 1.0 / @as(f32, @floatFromInt(frameRate));

    var selectedType: CellType = .sand;

    while (!rl.windowShouldClose()) {
        rl.beginDrawing();
        defer rl.endDrawing();
        rl.clearBackground(.yellow);

        if (rl.isWindowResized()) {
            screenHeight = rl.getScreenHeight();
            screenWidth = rl.getScreenWidth();
            rows = @divTrunc(screenHeight, cellStepY);
            cols = @divTrunc(screenWidth, cellStepX);

            try resizeBuffer(&drawBuffer, &shadowBuffer, allocator);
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
            else => {},
        }

        var row: isize = 0;
        while (row < rows) : (row += 1) {
            var col: isize = 0;
            while (col < cols) : (col += 1) {
                if (row == 0 or row == rows - 1 or col == 0 or col == cols - 1) {
                    drawBuffer.items[getInd(row, col)].updateAttrib(.wall);
                }
                const rect = rl.Rectangle{
                    .x = @as(f32, @floatFromInt(col * cellStepX)),
                    .y = @as(f32, @floatFromInt(row * cellStepY)),
                    .width = @floatFromInt(gridWidth),
                    .height = @floatFromInt(gridHeight),
                };

                if (rl.isMouseButtonDown(.left) and rl.checkCollisionPointRec(mouseVec, rect)) {
                    drawBuffer.items[getInd(row, col)].updateAttrib(selectedType);
                }
                if (rl.isMouseButtonPressed(.right) and rl.checkCollisionPointRec(mouseVec, rect)) {
                    drawBuffer.items[getInd(row, col)].updateAttrib(.empty);
                }

                const ind = getInd(row, col);
                const color: rl.Color = drawBuffer.items[ind].color;
                rl.drawRectangleRec(rect, color);
            }
        }

        const t = rl.getFrameTime();
        timeAccumulator += t;
        std.debug.print("{}\n", .{t});

        if (timeAccumulator > updateRate) {
            @memcpy(shadowBuffer.items, drawBuffer.items);
            row = 0;
            while (row < rows) : (row += 1) {
                if (@mod(row, 2) == 0) {
                    var col: isize = 0;
                    while (col < cols) : (col += 1) {
                        moveCell(&drawBuffer, &shadowBuffer, rand, row, col);
                    }
                } else {
                    var col: isize = cols - 1;
                    while (col >= 0) : (col -= 1) {
                        moveCell(&drawBuffer, &shadowBuffer, rand, row, col);
                    }
                }
            }
            timeAccumulator -= updateRate;
            @memcpy(drawBuffer.items, shadowBuffer.items);
        }
        rl.drawFPS(10, 10);
    }
}
