local Loader = require("../lib/loader")
local expect = require("../lib/expect")

local TYPES = {"Number", "String", "Boolean", "Table", "Any"}

return function(test)

    for _, typeName in TYPES do
        test(`creation of type {typeName}`, function()
            local loader = Loader.new()
            local Parameter = loader.require("Parameter")

            local func = Parameter[typeName]

            expect.truthy(func ~= nil, `constructor for type {typeName}`)
            
            local param = func("test")

            expect.truthy(param ~= nil, `parameter of type {typeName}`)
            expect.equal(param._type, string.lower(typeName), `parameter definition of type {typeName}`)
        end)
    end

    for _, typeName in TYPES do
        test(`creation of type {typeName} with nil`, function()
            local loader = Loader.new()
            local Parameter = loader.require("Parameter")

            local func = Parameter[typeName]

            expect.truthy(func ~= nil, `constructor for type {typeName}`)

            expect.errors(function()
                func(nil)
            end, "Name of Parameter has to be a string!")
        end)
    end

    test("optional parameter", function()
        local loader = Loader.new()
        local Parameter = loader.require("Parameter")

        local param = Parameter.Optional(Parameter.String("test"))

        expect.truthy(param._isOptional, "optional parameter creation")
    end)

    test("optional parameter on nil", function()
        local loader = Loader.new()
        local Parameter = loader.require("Parameter")

        expect.errors(function()
            Parameter.Optional(nil)
        end, "pParameter has to be of type 'Parameter'")
    end)

    test("no shared state", function()
        local loader = Loader.new()
        local Parameter = loader.require("Parameter")

        local p = Parameter.String("test")
        local op = Parameter.Optional(p)

        expect.truthy(op._isOptional, "optional parameter")
        expect.truthy(p._isOptional == nil, "non-optional parameter")
    end)
end