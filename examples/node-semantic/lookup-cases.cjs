'use strict';

// Frozen synthetic fixtures, separate from the historical catalogue benchmark.
const development = Object.freeze([
  'Where are the electric vehicle charging stations?',
  'How do I remove jammed paper from the printer?',
  'Where can I plug in my electric car?',
  'What is the weather tomorrow?',
  'Where are there no charging stations?',
  'How do I avoid removing jammed paper from the printer?',
  'What are the opening hours of the electric vehicle charging stations?',
  'How much does printer paper cost?',
  'Which deck has the car chargers?',
  'PR-104. Where are the charging stations?'
]);
const acceptance = Object.freeze([
  'EV-105. Where are the charging stations?',
  'How can I clear a paper jam in my printer?',
  'Where can I charge my electric car?',
  'How do I book a meeting room?',
  'Where are the charging stations not located?',
  'How can I clear a paper jam in my printer without opening the rear cover?',
  'Where are the free electric vehicle charging stations?',
  'How often should I service the printer?',
  'What steps will free a sheet stuck in the printer?',
  'EV-999. Where are the charging stations?'
]);
module.exports = { development, acceptance };
