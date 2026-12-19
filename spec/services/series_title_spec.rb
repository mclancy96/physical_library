require "rails_helper"

RSpec.describe SeriesTitle do
  {
    "Final Offer (Dreamland Billionaires, 3)" => [ "Final Offer", "Dreamland Billionaires", 3 ],
    "They Both Die at the End (They Both Die at the End Series, 1)" => [ "They Both Die at the End", "They Both Die at the End", 1 ],
    "Love Redesigned (Lakefront Billionaires Book 1)" => [ "Love Redesigned", "Lakefront Billionaires", 1 ],
    "The Drawing of the Three: (The Dark Tower #2)" => [ "The Drawing of the Three", "The Dark Tower", 2 ],
    "Cinder (Lunar Chronicles, Book 1)" => [ "Cinder", "Lunar Chronicles", 1 ],
    "Harry Potter and the Chamber of Secrets (Harry Potter, Book 2) (2)" => [ "Harry Potter and the Chamber of Secrets", "Harry Potter", 2 ],
    "Crowntide (The Lightlark Saga Book 4) (Volume 4)" => [ "Crowntide", "The Lightlark Saga", 4 ],
    "Words of Radiance (Stormlight Archive, 2.5)" => [ "Words of Radiance", "Stormlight Archive", 2.5 ]
  }.each do |raw, (title, series, position)|
    it "splits #{raw.inspect}" do
      result = described_class.split(raw)
      expect(result.to_a).to eq([ title, series, BigDecimal(position.to_s) ])
    end
  end

  [ "A Song of Ice and Fire", "A Dance with Dragons (A Song of Ice and Fire)", "12 Years a Slave (Movie Tie-In) (Penguin Classics)",
"Walden (Revised Edition, 2)", "Rework (2010)", "Plain Title" ].each do |raw|
    it "leaves #{raw.inspect} alone" do
      expect(described_class.split(raw)).to be_nil
    end
  end
end
