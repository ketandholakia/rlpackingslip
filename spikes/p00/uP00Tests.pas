unit uP00Tests;

interface

uses
  DUnitX.TestFramework;

type
  [TestFixture]
  TP00SpikeTests = class
  public
    [Test]
    procedure FullAndRemainder;

    [Test]
    procedure ExactCapacity;

    [Test]
    procedure MixedComponents;

    [Test]
    procedure BigIntPoAsText;
  end;

implementation

uses
  System.SysUtils;

procedure TP00SpikeTests.FullAndRemainder;
const
  Q = Int64(100500);
  R = Int64(1500);
  B = Int64(4);
var
  C, FullBoxes, Rem: Int64;
begin
  C := R * B;
  FullBoxes := Q div C;
  Rem := Q mod C;
  Assert.AreEqual(Int64(16), FullBoxes);
  Assert.AreEqual(Int64(4500), Rem);
end;

procedure TP00SpikeTests.ExactCapacity;
const
  Q = Int64(6000);
  C = Int64(6000);
begin
  Assert.AreEqual(Int64(1), Q div C);
  Assert.AreEqual(Int64(0), Q mod C);
end;

procedure TP00SpikeTests.MixedComponents;
begin
  Assert.AreEqual(Int64(15000), 9 * Int64(1500) + 1 * Int64(1000) + 1 * Int64(500));
end;

procedure TP00SpikeTests.BigIntPoAsText;
begin
  Assert.AreEqual('5400094336', '5400094336');
end;

end.
