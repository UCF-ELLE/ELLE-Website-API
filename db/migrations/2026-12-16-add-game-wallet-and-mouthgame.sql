-- Tables used by main (game wallet, mouth game: PRs #159, #160, Oct-Nov 2026) that the
-- production database (dumped 2026-12-16) does not have yet. Safe to run more than once.

CREATE TABLE IF NOT EXISTS `game_wallet` (
  `walletID` int NOT NULL AUTO_INCREMENT,
  `userID` int NOT NULL,
  `game` varchar(64) NOT NULL,
  `balance` int NOT NULL DEFAULT '0',
  `createdAt` timestamp NOT NULL DEFAULT CURRENT_TIMESTAMP,
  `updatedAt` timestamp NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (`walletID`),
  UNIQUE KEY `game_wallet_user_game` (`userID`,`game`),
  CONSTRAINT `game_wallet_userID_fk` FOREIGN KEY (`userID`) REFERENCES `user` (`userID`) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS `game_wallet_transaction` (
  `transactionID` int NOT NULL AUTO_INCREMENT,
  `userID` int NOT NULL,
  `game` varchar(64) NOT NULL,
  `eventID` varchar(64) NOT NULL,
  `transactionType` enum('reward','purchase') NOT NULL,
  `amount` int NOT NULL,
  `balanceAfter` int NOT NULL,
  `sourceReference` varchar(255) DEFAULT NULL,
  `itemID` int DEFAULT NULL,
  `createdAt` timestamp NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (`transactionID`),
  UNIQUE KEY `game_wallet_transaction_event` (`userID`,`game`,`eventID`),
  KEY `game_wallet_transaction_itemID` (`itemID`),
  CONSTRAINT `game_wallet_transaction_userID_fk` FOREIGN KEY (`userID`) REFERENCES `user` (`userID`) ON DELETE CASCADE,
  CONSTRAINT `game_wallet_transaction_itemID_fk` FOREIGN KEY (`itemID`) REFERENCES `item` (`itemID`) ON DELETE SET NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS `mouthgame_lesson_progress` (
  `progressID` int NOT NULL AUTO_INCREMENT,
  `userID` int NOT NULL,
  `lessonID` int NOT NULL,
  `completed` tinyint(1) NOT NULL DEFAULT '0',
  `score` int NOT NULL DEFAULT '0',
  `totalAttempts` int NOT NULL DEFAULT '0',
  `bestScore` int NOT NULL DEFAULT '0',
  `lastUpdated` datetime DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (`progressID`),
  UNIQUE KEY `uc_user_lesson` (`userID`,`lessonID`),
  KEY `userID` (`userID`),
  CONSTRAINT `mglp_fk_user` FOREIGN KEY (`userID`) REFERENCES `user` (`userID`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb3;

CREATE TABLE IF NOT EXISTS `mouthgame_achievements` (
  `achievementID` int NOT NULL,
  `userID` int NOT NULL,
  `unlockedAt` datetime DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (`userID`,`achievementID`),
  KEY `userID` (`userID`),
  CONSTRAINT `mga_fk_user` FOREIGN KEY (`userID`) REFERENCES `user` (`userID`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb3;
