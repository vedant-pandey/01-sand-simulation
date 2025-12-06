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

fn resizeBuffer(drawBuffer: *std.ArrayList(Cell), shadowBuffer: *std.ArrayList(Cell), allocator: std.mem.Allocator) !void {
    std.debug.print("Resizing buffer from {} to {}\n", .{ drawBuffer.items.len, rows * cols });
    drawBuffer.clearRetainingCapacity();
    try drawBuffer.resize(allocator, @intCast(rows * cols));
    @memset(drawBuffer.items, .{});

    shadowBuffer.clearRetainingCapacity();
    try shadowBuffer.resize(allocator, @intCast(rows * cols));
    @memset(shadowBuffer.items, .{});

    std.debug.print("Buffer resized {}\n", .{drawBuffer.items.len});
}

const Attributes = struct {
    type: CellType = .empty,
    dir: Directions = .{},
    allowedDir: u8 = 0,
    color: rl.Color = .white,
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

inline fn isValid(drawBuffer: *const std.ArrayList(Cell), shadowBuffer: *const std.ArrayList(Cell), row: isize, col: isize) bool {
    return row >= 0 and col >= 0 and row < rows and col < cols and drawBuffer.items[getInd(row, col)].attributes.type == .empty and shadowBuffer.items[getInd(row, col)].attributes.type == .empty;
}

inline fn isValidV(drawBuffer: *const std.ArrayList(Cell), shadowBuffer: *const std.ArrayList(Cell), coor: Vec2) bool {
    const ind = getIndV(coor);
    return ind >= 0 and ind < drawBuffer.items.len and drawBuffer.items[getIndV(coor)].attributes.type != .wall and shadowBuffer.items[getIndV(coor)].attributes.type == .empty;
}

pub fn getAtV(self: *const std.ArrayList(Cell), coor: Vec2) *Cell {
    return &self.items[getIndV(coor)];
}
pub fn setAtV(self: *std.ArrayList(Cell), coor: Vec2, cell: Cell) void {
    self.items[getIndV(coor)] = cell;
}

inline fn moveCell(drawBuffer: *const std.ArrayList(Cell), shadowBuffer: *std.ArrayList(Cell), rand: std.Random, row: isize, col: isize) void {
    const cur = Vec2{ .x = @floatFromInt(row), .y = @floatFromInt(col) };
    var nextCoor = Vec2{ .x = @floatFromInt(row), .y = @floatFromInt(col) };
    const attrib = getAtV(drawBuffer, cur).attributes;

    rand.shuffle(Direction, &DirList);
    inline for (DirList) |aim| {
        nextCoor = aim.nextV(cur);
        if ((attrib.allowedDir & @intFromEnum(aim)) != 0 and isValidV(drawBuffer, shadowBuffer, nextCoor)) {
            getAtV(shadowBuffer, nextCoor).attributes = attrib;
            getAtV(shadowBuffer, cur).attributes = .{};
            break;
        }
    }
}

const CellType = enum(u8) {
    empty,
    sand,
    smoke,
    wall,
};

const Directions = packed struct(u8) {
    up: bool = false,
    up_left: bool = false,
    left: bool = false,
    down_left: bool = false,
    down: bool = false,
    down_right: bool = false,
    right: bool = false,
    up_right: bool = false,
};

const Cell = struct {
    attributes: Attributes = .{},

    pub fn updateAttrib(self: *@This(), cellType: CellType) void {
        self.attributes = switch (cellType) {
            .empty => .{
                .type = .empty,
                .dir = .{},
                .color = rl.Color.white,
            },
            .sand => .{
                .type = .sand,
                .dir = .{
                    .down = true,
                    .down_left = true,
                    .down_right = true,
                },
                .allowedDir = @intFromEnum(Direction.bottom) | @intFromEnum(Direction.bottom_left) | @intFromEnum(Direction.bottom_right),
                .color = rl.Color.brown,
            },
            .smoke => .{
                .type = .smoke,
                .dir = .{
                    .up = true,
                    .up_left = true,
                    .up_right = true,
                    .left = true,
                    .right = true,
                },
                .allowedDir = @intFromEnum(Direction.top) | @intFromEnum(Direction.top_left) | @intFromEnum(Direction.top_right) | @intFromEnum(Direction.left) | @intFromEnum(Direction.right),
                .color = rl.Color.dark_gray,
            },
            .wall => .{
                .type = .wall,
                .dir = .{},
                .color = rl.Color.black,
            },
        };
    }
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

    const frameRate: i32 = 120;

    rl.setTargetFPS(frameRate);
    rl.setWindowPosition(-393, -1311);
    rl.setExitKey(.q);

    // gridWidth = 10;
    // gridHeight = 10;
    // gridSpacingX = 1;
    // gridSpacingY = 1;

    cellStepX = gridWidth + gridSpacingX;
    cellStepY = gridHeight + gridSpacingY;

    rows = @divTrunc(screenHeight, cellStepY);
    cols = @divTrunc(screenWidth, cellStepX);
    var drawBuffer = try std.ArrayList(Cell).initCapacity(allocator, @intCast(rows * cols));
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
        rl.clearBackground(.light_gray);
        rl.drawFPS(100, 100);

        if (rl.isWindowResized()) {
            screenHeight = rl.getScreenHeight();
            screenWidth = rl.getScreenWidth();
            rows = @divTrunc(screenHeight, cellStepY);
            cols = @divTrunc(screenWidth, cellStepX);

            try resizeBuffer(&drawBuffer, &shadowBuffer, allocator);
        }

        const mouseVec = rl.getMousePosition();

        switch (rl.getKeyPressed()) {
            .zero => {
                selectedType = .sand;
            },
            .one => {
                selectedType = .smoke;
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
                const color: rl.Color = drawBuffer.items[ind].attributes.color;
                rl.drawRectangleRec(rect, color);
                // rl.drawCircleV(.{ .y = @floatFromInt(row * gridWidth), .x = @floatFromInt(col * gridHeight) }, @floatFromInt(@divTrunc(gridWidth, 2)), color);
            }
        }

        timeAccumulator += rl.getFrameTime();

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
            @memcpy(shadowBuffer.items, drawBuffer.items);
        }
    }
}
